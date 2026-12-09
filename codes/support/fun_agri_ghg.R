##### SUPPORT: Shared IPCC 2019 Tier 1 + GWP100 agricultural GHG accounting helpers
##### Reuses authoritative constants from codes/support/dictionaries/pasture_reference_constants.csv

load_agri_ghg_constants <- function(path = "codes/support/dictionaries/pasture_reference_constants.csv") {
  if (!file.exists(path)) {
    stop(sprintf("[fun_agri_ghg] Constants file not found: %s", path), call. = FALSE)
  }
  df <- utils::read.csv(path, stringsAsFactors = FALSE)
  if (!all(c("param", "value") %in% names(df))) {
    stop(sprintf("[fun_agri_ghg] Constants file missing 'param'/'value' columns: %s", path), call. = FALSE)
  }
  vals <- suppressWarnings(as.numeric(df$value))
  if (anyNA(vals)) {
    bad <- df$param[is.na(vals)]
    stop(sprintf("[fun_agri_ghg] Non-numeric constant(s) in %s: %s", path, paste(bad, collapse = ", ")), call. = FALSE)
  }
  stats::setNames(vals, as.character(df$param))
}

resolve_agri_gwp <- function(gwp_version = "AR6", consts = load_agri_ghg_constants()) {
  ver <- toupper(trimws(as.character(gwp_version)[1L]))
  if (is.na(ver) || !ver %in% c("AR6", "AR5", "AR4")) {
    stop(sprintf("[fun_agri_ghg] Unsupported GWP_VERSION '%s'; allowed: AR6, AR5, AR4.", as.character(gwp_version)[1L]), call. = FALSE)
  }
  ch4_k <- paste0("GWP_CH4_", ver)
  n2o_k <- paste0("GWP_N2O_", ver)
  if (!all(c(ch4_k, n2o_k) %in% names(consts))) {
    stop(sprintf("[fun_agri_ghg] Missing GWP constants '%s'/'%s'.", ch4_k, n2o_k), call. = FALSE)
  }
  c(ch4 = unname(consts[[ch4_k]]), n2o = unname(consts[[n2o_k]]))
}

compute_cropland_ghg_dt <- function(dt, gwp_version = "AR6", consts = NULL) {
  if (is.null(consts)) consts <- load_agri_ghg_constants()
  gwp <- resolve_agri_gwp(gwp_version, consts)
  req_const <- c(
    "C_to_CO2", "N2O_N_to_N2O",
    "EF1_synth_ipcc2019", "Frac_GASF_ipcc2019", "EF4_volat_ipcc2019",
    "Frac_LEACH_ipcc2019", "EF5_leach_ipcc2019"
  )
  miss_c <- setdiff(req_const, names(consts))
  if (length(miss_c) > 0L) {
    stop(sprintf("[fun_agri_ghg] Missing constant(s): %s", paste(miss_c, collapse = ", ")), call. = FALSE)
  }

  c_co2   <- unname(consts[["C_to_CO2"]])
  n_n2o   <- unname(consts[["N2O_N_to_N2O"]])
  ef1     <- unname(consts[["EF1_synth_ipcc2019"]])
  ind_f   <- unname(consts[["Frac_GASF_ipcc2019"]]) * unname(consts[["EF4_volat_ipcc2019"]]) +
             unname(consts[["Frac_LEACH_ipcc2019"]]) * unname(consts[["EF5_leach_ipcc2019"]])
  gwp_n2o <- unname(gwp[["n2o"]])

  if (!data.table::is.data.table(dt)) {
    dt <- data.table::as.data.table(dt)
  }
  if (!"area_ha" %in% names(dt)) {
    if ("area_km2" %in% names(dt)) {
      dt[, area_ha := as.numeric(area_km2) * 100]
    } else {
      stop("[fun_agri_ghg] compute_cropland_ghg_dt() requires 'area_ha' or 'area_km2'.", call. = FALSE)
    }
  }
  if (!all(c("n_fert_kg_ha", "soc_flux_t_c_ha_yr") %in% names(dt))) {
    stop("[fun_agri_ghg] compute_cropland_ghg_dt() requires 'n_fert_kg_ha' and 'soc_flux_t_c_ha_yr'.", call. = FALSE)
  }

  is_active <- !is.na(dt$area_ha) & dt$area_ha > 0
  if ("crop_code" %in% names(dt)) {
    is_active <- is_active & (is.na(dt$crop_code) | as.character(dt$crop_code) != "OthAgr")
  }

  a_ha <- as.numeric(dt$area_ha)
  nf   <- as.numeric(dt$n_fert_kg_ha)
  sf   <- as.numeric(dt$soc_flux_t_c_ha_yr)

  n_active      <- sum(is_active)
  n_na_nfert    <- sum(is_active & !is.finite(nf))
  n_na_soc_flux <- sum(is_active & !is.finite(sf))
  if (n_na_nfert > 0L || n_na_soc_flux > 0L) {
    message(sprintf(
      "  [fun_agri_ghg] Missing inputs on %d active rows: n_fert_kg_ha NA/non-finite=%d, soc_flux_t_c_ha_yr NA/non-finite=%d",
      n_active, n_na_nfert, n_na_soc_flux
    ))
  }

  n_kg     <- data.table::fifelse(is_active & is.finite(nf), nf * a_ha, NA_real_)
  co2_soc  <- data.table::fifelse(is_active & is.finite(sf), -sf * a_ha * c_co2, NA_real_)
  n2o_dir  <- (n_kg / 1000) * ef1 * n_n2o
  n2o_ind  <- (n_kg / 1000) * ind_f * n_n2o
  n2o_tot  <- n2o_dir + n2o_ind
  ghg_ex   <- gwp_n2o * n2o_tot
  ghg_tot  <- data.table::fifelse(
    !is.na(co2_soc) | !is.na(ghg_ex),
    data.table::fifelse(is.na(co2_soc), 0, co2_soc) + data.table::fifelse(is.na(ghg_ex), 0, ghg_ex),
    NA_real_
  )

  dt[, `:=`(
    n_synth_applied_kg         = n_kg,
    co2_soc_t                  = co2_soc,
    n2o_synth_fert_direct_t    = n2o_dir,
    n2o_synth_fert_indirect_t  = n2o_ind,
    n2o_synth_fert_total_t     = n2o_tot,
    ghg_cropland_ex_soc_co2e_t = ghg_ex,
    ghg_cropland_co2e_t        = ghg_tot
  )]
  data.table::setattr(dt, "ghg_missing_audit", list(
    n_active      = n_active,
    n_na_nfert    = n_na_nfert,
    n_na_soc_flux = n_na_soc_flux
  ))
  dt
}
