##### CODE 15: aggregate 1 km cropland results to SimU and GLOBIOM LU grid
##### Uses unified 1 km x GLOBIOM fractional crosswalk (ibiom_master_xwalk_1km_globiom.parquet)
##### with transparent fallback to legacy CELLCODE_SimU_mapping.csv + SimU_CR_LU_map.rds in isolated fixtures.

out_base_15 <- file.path(get_output_dir(), RESULT_TAG)
agg_dir_15  <- file.path(out_base_15, "aggregated")
use_unified_xwalk <- exists("master_xwalk_globiom_pq_path", inherits = TRUE) &&
                     nzchar(master_xwalk_globiom_pq_path) &&
                     file.exists(master_xwalk_globiom_pq_path) &&
                     !(exists("PREFER_LEGACY_SIMU_XWALK", inherits = TRUE) && isTRUE(PREFER_LEGACY_SIMU_XWALK))

has_mem_alloc <- exists("agg_res", inherits = TRUE) && is.list(agg_res) &&
                 identical(agg_res$run_id, RESULT_TAG) && !is.null(agg_res$final_alloc)
agg_path <- file.path(agg_dir_15, sprintf("%s_cropland_aggregated.rds", RESULT_TAG))
if (!has_mem_alloc && !isTRUE(use_unified_xwalk)) {
  if (file.exists(agg_path)) {
    agg_res <- readRDS(agg_path)
  } else {
    agg_res <- list(
      run_id       = RESULT_TAG,
      final_alloc  = arrow::read_parquet(file.path(agg_dir_15, sprintf("%s_cropland_alloc.parquet", RESULT_TAG))),
      crop_summary = arrow::read_parquet(file.path(agg_dir_15, sprintf("%s_cropland_crop_summary.parquet", RESULT_TAG)))
    )
  }
  has_mem_alloc <- TRUE
}

country_lookup   <- load_lookup_csv(country_lookup_csv, req_cols = c("nuts0_id", "globiom_region", "in_eu28_lum"), key_cols = "nuts0_id")
lum_crop_classes <- load_lookup_csv(lum_crop_classes_csv, req_cols = c("lum_class", "mgmt_class", "globiom_tech"), key_cols = "mgmt_class")

if (has_mem_alloc) {
  if (!identical(agg_res$run_id, RESULT_TAG)) stop("[15_aggregate_simu_lu] Run ID mismatch in agg_res.")
  alloc_dt   <- data.table::as.data.table(agg_res$final_alloc)[, grid_id := as.character(grid_id)]
  alloc_cols <- names(alloc_dt)
  yrs_str_15 <- paste(sort(unique(as.character(agg_res$crop_summary$year))), collapse = ",")
  split_ids  <- if ("nuts0_id" %in% alloc_cols) sort(unique(as.character(alloc_dt$nuts0_id))) else NA_character_
} else {
  crop_sum_pq <- file.path(agg_dir_15, sprintf("%s_cropland_crop_summary.parquet", RESULT_TAG))
  alloc_pq    <- file.path(agg_dir_15, sprintf("%s_cropland_alloc.parquet", RESULT_TAG))
  crop_summary_15 <- data.table::as.data.table(arrow::read_parquet(crop_sum_pq))
  agg_res    <- list(run_id = RESULT_TAG, crop_summary = crop_summary_15)
  alloc_ds   <- arrow::open_dataset(alloc_pq)
  alloc_cols <- names(alloc_ds)
  yrs_str_15 <- paste(sort(unique(as.character(crop_summary_15$year))), collapse = ",")
  split_ids  <- sort(unique(as.character(crop_summary_15$nuts0_id)))
}

attr_vars <- intersect(c("yield_t_ha", extra_vars), alloc_cols)
attr_w    <- paste0("w.", attr_vars)
ghg_ext_vars <- intersect(
  c("n_synth_applied_kg", "co2_soc_t", "n2o_synth_fert_direct_t",
    "n2o_synth_fert_indirect_t", "n2o_synth_fert_total_t",
    "ghg_cropland_ex_soc_co2e_t", "ghg_cropland_co2e_t"),
  alloc_cols
)
need_alloc_cols <- intersect(
  unique(c("grid_id", "nuts0_id", "year", "crop_code", "mgmt_class", "area_km2", attr_vars, ghg_ext_vars)),
  alloc_cols
)

eu28_globiom_regions <- as.character(country_lookup[in_eu28_lum == TRUE]$globiom_region)
tech_map <- dplyr::as_tibble(lum_crop_classes[, .(mgmt_class, ALLTECH = globiom_tech)])

if (isTRUE(use_unified_xwalk)) {
  check_file_hydrated(master_xwalk_globiom_pq_path, check_magic = TRUE)
  xw_ds <- arrow::open_dataset(master_xwalk_globiom_pq_path)

  ## Stream cropland_alloc & unified GLOBIOM xwalk country-by-country to keep peak RAM O(1 country)
  tech_lkp <- stats::setNames(as.character(tech_map$ALLTECH), as.character(tech_map$mgmt_class))
  simu_sum_cols <- c(attr_vars, attr_w)

  total_alloc_km2  <- 0
  mapped_alloc_km2 <- 0
  xw_alloc_km2     <- 0
  mapped_ghg       <- 0
  simu0_km2        <- 0
  simu_chunks      <- vector("list", length(split_ids))
  luid_chunks      <- vector("list", length(split_ids))

  for (idx_c in seq_along(split_ids)) {
    c_id <- split_ids[idx_c]
    a_c <- if (has_mem_alloc) {
      if (is.na(c_id)) alloc_dt else alloc_dt[nuts0_id == c_id]
    } else {
      data.table::as.data.table(dplyr::collect(dplyr::select(
        dplyr::filter(alloc_ds, nuts0_id == c_id),
        dplyr::all_of(need_alloc_cols)
      )))[, grid_id := as.character(grid_id)]
    }
    if (nrow(a_c) == 0L) next
    ids_c <- unique(a_c$grid_id)

    xw_q <- dplyr::select(
      xw_ds,
      grid_id, nuts0_id, globiom_simu_id, area_share_of_1km_cell,
      globiom_country, globiom_luid, globiom_altitude, globiom_slope, globiom_soil, terra_globiom
    )
    if (!is.na(c_id)) xw_q <- dplyr::filter(xw_q, nuts0_id == c_id)
    xw_c_tbl <- data.table::as.data.table(dplyr::collect(xw_q))[grid_id %in% ids_c]
    if ("nuts0_id" %in% names(xw_c_tbl)) xw_c_tbl[, nuts0_id := NULL]
    mapped_ids_c <- unique(xw_c_tbl$grid_id)

    total_alloc_km2  <- total_alloc_km2 + sum(a_c$area_km2, na.rm = TRUE)
    mapped_alloc_km2 <- mapped_alloc_km2 + sum(a_c[grid_id %in% mapped_ids_c]$area_km2, na.rm = TRUE)
    if ("ghg_cropland_co2e_t" %in% ghg_ext_vars) {
      mapped_ghg <- mapped_ghg + sum(a_c[grid_id %in% mapped_ids_c]$ghg_cropland_co2e_t, na.rm = TRUE)
    }

    xw_c <- merge(a_c, xw_c_tbl, by = "grid_id", all.x = FALSE, allow.cartesian = TRUE)
    rm(a_c, xw_c_tbl)
    xw_c[, area_km2 := area_km2 * area_share_of_1km_cell]
    for (v in attr_vars) {
      val_vec <- as.numeric(xw_c[[v]])
      xw_c[, (paste0("w.", v)) := ifelse(is.na(val_vec), 0, area_km2)]
      xw_c[, (v) := ifelse(is.na(val_vec), 0, val_vec * area_km2)]
    }
    for (gv in ghg_ext_vars) {
      xw_c[, (gv) := as.numeric(get(gv)) * area_share_of_1km_cell]
    }
    xw_alloc_km2 <- xw_alloc_km2 + sum(xw_c$area_km2, na.rm = TRUE)
    simu0_km2    <- simu0_km2 + sum(xw_c[terra_globiom == FALSE]$area_km2, na.rm = TRUE)

    simu_chunks[[idx_c]] <- xw_c[
      !is.na(globiom_simu_id),
      c(.(area_km2 = sum(area_km2)),
        lapply(.SD[, ..simu_sum_cols], sum),
        if (length(ghg_ext_vars) > 0L) lapply(.SD[, ..ghg_ext_vars], function(x) if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)) else list()),
      by = .(simu_id = as.character(globiom_simu_id), mgmt_class, crop_code, year)
    ]

    xw_c[, ALLTECH := unname(tech_lkp[as.character(mgmt_class)])]
    luid_keep <- xw_c$terra_globiom == TRUE & !is.na(xw_c$globiom_luid) &
      !is.na(xw_c$globiom_country) & (xw_c$globiom_country %in% eu28_globiom_regions)
    if (anyNA(xw_c$ALLTECH[luid_keep])) {
      bad_mc <- unique(xw_c$mgmt_class[luid_keep & is.na(xw_c$ALLTECH)])
      stop(sprintf("[15_aggregate_simu_lu] Unmapped mgmt_class in globiom_tech: %s", paste(bad_mc, collapse = ", ")))
    }
    luid_chunks[[idx_c]] <- xw_c[
      luid_keep,
      c(.(area_km2 = sum(area_km2)), lapply(.SD, sum)),
      by = .(ANYREGION = as.character(globiom_country), AllColRow = as.character(globiom_luid),
             AltiClass = as.character(globiom_altitude), SlpClass = as.character(globiom_slope),
             SoilClass = as.character(globiom_soil), crop_code, ALLTECH),
      .SDcols = c(attr_vars, attr_w)
    ]
    rm(xw_c, luid_keep)
    gc(verbose = FALSE)
  }
  if (exists("alloc_dt", inherits = FALSE)) rm(alloc_dt)
  if (exists("agg_res", inherits = FALSE) && is.list(agg_res)) agg_res$final_alloc <- NULL
  gc(verbose = FALSE)

  ## Conservation check across mapped GLOBIOM xwalk cells + explicit accounting of coastal/island exclusions
  if (mapped_alloc_km2 > 0 && abs(xw_alloc_km2 - mapped_alloc_km2) > 1e-5 * mapped_alloc_km2) {
    stop(sprintf("[15_aggregate_simu_lu] Area conservation failed on unified GLOBIOM xwalk: xwalk=%.6f km2 vs mapped=%.6f km2",
                 xw_alloc_km2, mapped_alloc_km2))
  }
  unmapped_km2   <- max(0, total_alloc_km2 - mapped_alloc_km2)
  unmapped_share <- if (total_alloc_km2 > 0) unmapped_km2 / total_alloc_km2 else 0
  if (unmapped_share > 0.10) {
    stop(sprintf("[15_aggregate_simu_lu] Unmapped non-GLOBIOM cells exceed 10%% (%.2f%%: %.4f km2 of %.4f km2); check master xwalk integrity.",
                 100 * unmapped_share, unmapped_km2, total_alloc_km2))
  }
  if (unmapped_km2 > 1e-5) {
    message(sprintf("  [15_aggregate_simu_lu] Excluded %.2f km2 (%.2f%% of EU cropland) on coastal/island cells outside 5-arcmin GLOBIOM mask.",
                    unmapped_km2, 100 * unmapped_share))
    if (exists("manifest_fallbacks", inherits = TRUE)) {
      manifest_fallbacks[[length(manifest_fallbacks) + 1L]] <- new_fallback_entry(
        stage = "15_aggregate_simu_lu", nuts0_id = "EU",
        year = yrs_str_15,
        kind = "globiom_xwalk_unmapped_cells",
        requested = "all EU 1 km cropland cells in GLOBIOM 5-arcmin xwalk",
        used = sprintf("mapped cells only (%.2f%% excluded outside 5-arcmin mask)", 100 * unmapped_share),
        affected_share = unmapped_share,
        reason = "Coastal/island INSPIRE 1 km cells outside GLOBIOM 5-arcmin polygon coverage"
      )
    }
  }

  simu_joined <- data.table::rbindlist(simu_chunks, use.names = TRUE, fill = TRUE)[
    ,
    c(.(area_km2 = sum(area_km2)),
      lapply(.SD[, ..simu_sum_cols], sum),
      if (length(ghg_ext_vars) > 0L) lapply(.SD[, ..ghg_ext_vars], function(x) if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)) else list()),
    by = .(simu_id, mgmt_class, crop_code, year)
  ]
  rm(simu_chunks)
  if (mapped_alloc_km2 > 0 && abs(sum(simu_joined$area_km2, na.rm = TRUE) - xw_alloc_km2) > 1e-5 * max(1, xw_alloc_km2)) {
    stop("[15_aggregate_simu_lu] Area dropped due to NA globiom_simu_id in unified GLOBIOM xwalk.")
  }
  if ("ghg_cropland_co2e_t" %in% ghg_ext_vars) {
    simu_ghg <- sum(simu_joined$ghg_cropland_co2e_t, na.rm = TRUE)
    if (abs(simu_ghg - mapped_ghg) > 1e-5 * max(1, abs(mapped_ghg))) {
      stop(sprintf("[15_aggregate_simu_lu] Extensive GHG conservation failed on unified xwalk: simu=%.6f vs mapped=%.6f",
                   simu_ghg, mapped_ghg))
    }
  }
  if (mapped_alloc_km2 > 0 && simu0_km2 > 0) {
    message(sprintf("  [15_aggregate_simu_lu] Preserved %.4f km2 (%.3f%% of mapped) on terra_globiom == FALSE (SimUID == 0)",
                    simu0_km2, 100 * simu0_km2 / mapped_alloc_km2))
  }

  luid_res <- data.table::rbindlist(luid_chunks, use.names = TRUE, fill = TRUE)[
    ,
    c(.(area_km2 = sum(area_km2)), lapply(.SD, sum)),
    by = .(ANYREGION, AllColRow, AltiClass, SlpClass, SoilClass, crop_code, ALLTECH),
    .SDcols = c(attr_vars, attr_w)
  ] %>% dplyr::as_tibble()
  rm(luid_chunks)
  gc(verbose = FALSE)
} else {
  message("  [15_aggregate_simu_lu] Unified GLOBIOM xwalk unavailable; using legacy CELLCODE_SimU_mapping.csv + SimU_CR_LU_map.rds.")
  if (exists("manifest_fallbacks", inherits = TRUE)) {
    manifest_fallbacks[[length(manifest_fallbacks) + 1L]] <- new_fallback_entry(
      stage = "15_aggregate_simu_lu", nuts0_id = "EU",
      year = paste(sort(unique(as.character(agg_res$crop_summary$year))), collapse = ","),
      kind = "legacy_simu_xwalk_fallback",
      requested = if (exists("master_xwalk_globiom_pq_path")) master_xwalk_globiom_pq_path else "unified_xwalk",
      used = paste(cell_simu_map_path, simu_map_path, sep = "; "),
      affected_share = 1.0,
      reason = "Unified 1 km x GLOBIOM crosswalk absent or PREFER_LEGACY_SIMU_XWALK set"
    )
  }
  check_file_hydrated(cell_simu_map_path, check_magic = FALSE)
  cropmap <- standardize_spatial_keys(data.table::fread(cell_simu_map_path))[, .(grid_id = as.character(grid_id), simu_id = as.character(simu_id))]
  cropmap <- unique(cropmap[grid_id %in% res_ids])

  ## Area-weighted sums of per-ha attributes + extensive GHG sums through spatial aggregation
  simu_joined <- dplyr::as_tibble(alloc_dt) %>%
    dplyr::left_join(dplyr::as_tibble(cropmap), by = "grid_id", relationship = "many-to-many") %>%
    dplyr::mutate(
      dplyr::across(dplyr::all_of(attr_vars), ~ ifelse(is.na(.x), 0, area_km2), .names = "w.{.col}"),
      dplyr::across(dplyr::all_of(attr_vars), ~ dplyr::coalesce(.x * area_km2, 0))
    ) %>%
    dplyr::group_by(simu_id, mgmt_class, crop_code, year) %>%
    dplyr::summarise(
      dplyr::across(c(area_km2, dplyr::all_of(attr_vars), dplyr::all_of(attr_w)), sum),
      dplyr::across(dplyr::all_of(ghg_ext_vars), ~ if (all(is.na(.x))) NA_real_ else sum(.x, na.rm = TRUE)),
      .groups = "drop"
    )

  ## Conservation check against ALL 1 km cells in final_alloc
  total_alloc_km2  <- sum(alloc_dt$area_km2, na.rm = TRUE)
  mapped_alloc_km2 <- sum(alloc_dt[grid_id %in% unique(cropmap$grid_id)]$area_km2, na.rm = TRUE)
  simu_alloc_km2   <- sum(simu_joined[!is.na(simu_joined$simu_id), ]$area_km2, na.rm = TRUE)
  if (total_alloc_km2 > 0 && abs(mapped_alloc_km2 - total_alloc_km2) > 1e-5 * max(1, total_alloc_km2)) {
    stop(sprintf("[15_aggregate_simu_lu] Unmapped 1 km cropland cells dropped by legacy SimU mapping: mapped=%.6f km2 vs total=%.6f km2",
                 mapped_alloc_km2, total_alloc_km2))
  }
  if (mapped_alloc_km2 > 0 && abs(simu_alloc_km2 - mapped_alloc_km2) > 1e-6 * mapped_alloc_km2) {
    stop(sprintf("[15_aggregate_simu_lu] Area conservation failed on SimU mapping: simu=%.6f km2 vs mapped=%.6f km2",
                 simu_alloc_km2, mapped_alloc_km2))
  }

  ## Aggregate further to GLOBIOM LU units (ALLCOLROW, AltiClass, SlpClass, SoilClass)
  check_file_hydrated(simu_map_path, check_magic = TRUE)
  full_map <- readRDS(simu_map_path) %>%
    dplyr::rename(AllColRow = ALLCOLROW, ANYREGION = ALLCOUNTRY, AEZCLASS = AezClass) %>%
    dplyr::select(-dplyr::any_of("ColRow30")) %>%
    standardize_spatial_keys() %>%
    dplyr::as_tibble() %>%
    dplyr::mutate(simu_id = as.character(simu_id))

  luid_res <- dplyr::as_tibble(simu_joined) %>%
    dplyr::filter(!is.na(simu_id)) %>%
    dplyr::left_join(full_map, by = "simu_id") %>%
    dplyr::filter(!is.na(ANYREGION), ANYREGION %in% eu28_globiom_regions) %>%
    dplyr::left_join(tech_map, by = "mgmt_class")
  if (anyNA(luid_res$ALLTECH)) {
    bad_mc <- unique(luid_res$mgmt_class[is.na(luid_res$ALLTECH)])
    stop(sprintf("[15_aggregate_simu_lu] Unmapped mgmt_class in globiom_tech: %s", paste(bad_mc, collapse = ", ")))
  }
  luid_res <- luid_res %>%
    dplyr::group_by(ANYREGION, AllColRow, AltiClass, SlpClass, SoilClass, crop_code, ALLTECH) %>%
    dplyr::summarise(dplyr::across(c(area_km2, dplyr::all_of(attr_vars), dplyr::all_of(attr_w)), sum), .groups = "drop")
}

## Canonical SimU summary table (before GLOBIOM LU aggregation & boundary rename)
simu_summary <- data.table::as.data.table(simu_joined)[!is.na(simu_id)]
for (v in attr_vars) {
  wcol <- paste0("w.", v)
  simu_summary[, (v) := ifelse(get(wcol) > 0, get(v) / get(wcol), NA_real_)]
}
simu_summary[, area_ha := area_km2 * 100]
simu_summary[, (attr_w) := NULL]

for (v in attr_vars) {
  wcol <- paste0("w.", v)
  luid_res[[v]] <- ifelse(luid_res[[wcol]] > 0, luid_res[[v]] / luid_res[[wcol]], NA_real_)
}

## Map internal snake_case attribute names back to GLOBIOM CROP_DATA boundary ALLITEM tokens
globiom_item_map <- c(
  BaseArea           = "BaseArea",
  yield_t_ha         = "YLD",
  n_fert_kg_ha       = "FTN",
  irri_water_mm      = "IRGA",
  soc_t_c_ha         = "OCPD",
  soc_flux_t_c_ha_yr = "dOCPD"
)

globiom_lu <- luid_res %>%
  dplyr::mutate(BaseArea = area_km2 / 10, SPECIES = crop_code) %>%
  dplyr::select(-crop_code, -area_km2, -dplyr::all_of(attr_w)) %>%
  dplyr::filter(!(SPECIES == "OthAgr" & ALLTECH != "OthAgr")) %>%
  tidyr::pivot_longer(c(BaseArea, dplyr::all_of(attr_vars)), names_to = "ALLITEM", values_to = "value") %>%
  dplyr::filter(!is.na(value)) %>%
  dplyr::mutate(
    ALLITEM = dplyr::recode(ALLITEM, !!!globiom_item_map),
    ALLITEM = ifelse(ALLITEM == "YLD", SPECIES, ALLITEM)
  )

simu_dir     <- file.path(out_base_15, "simu_res")
dir.create(simu_dir, recursive = TRUE, showWarnings = FALSE)
simu_rds     <- file.path(simu_dir, sprintf("%s_cropland_simu_globiom.rds", RESULT_TAG))
simu_sum_pq  <- file.path(simu_dir, sprintf("%s_cropland_simu_summary.parquet", RESULT_TAG))
globiom_pq   <- file.path(simu_dir, sprintf("%s_cropland_globiom_lu.parquet", RESULT_TAG))

simu_out <- list(run_id = RESULT_TAG, simu_summary = simu_summary, globiom_lu = globiom_lu)
write_simu_rds_15 <- !exists("KEEP_INTERMEDIATES", inherits = TRUE) || isTRUE(KEEP_INTERMEDIATES) ||
                     (exists("SKIP_EXISTING", inherits = TRUE) && isTRUE(SKIP_EXISTING))
if (write_simu_rds_15) {
  save_rds_atomic(simu_out, simu_rds)
}
save_parquet_atomic(simu_summary, simu_sum_pq)
save_parquet_atomic(globiom_lu, globiom_pq)

out_layer_cat <- file.path(out_base_15, "cropland_layer_catalogue.csv")
manifest_rel  <- file.path(out_base_15, "cropland_run_manifest.json")
yrs_str       <- paste(sort(unique(agg_res$crop_summary$year)), collapse = ",")

write_output_sidecar(
  data_path     = simu_sum_pq,
  product_name  = "ibiom_cropland_simu_summary_parquet",
  run_id        = RESULT_TAG,
  year          = yrs_str,
  domain        = "cropland",
  spatial_meta  = list(crs_epsg = "EPSG:3035", unit_id = "simu_id x crop_code x mgmt_class", n_rows = nrow(simu_summary)),
  legend_file   = if (file.exists(out_layer_cat)) out_layer_cat else NULL,
  manifest_path = if (file.exists(manifest_rel)) manifest_rel else NULL
)
write_output_sidecar(
  data_path     = globiom_pq,
  product_name  = "ibiom_cropland_globiom_lu_parquet",
  run_id        = RESULT_TAG,
  year          = yrs_str,
  domain        = "cropland",
  spatial_meta  = list(crs_epsg = "EPSG:3035", unit_id = "ANYREGION x AllColRow x AltiClass x SlpClass x SoilClass", n_rows = nrow(globiom_lu)),
  legend_file   = if (file.exists(out_layer_cat)) out_layer_cat else NULL,
  manifest_path = if (file.exists(manifest_rel)) manifest_rel else NULL
)

message(sprintf("  [15_aggregate_simu_lu] Saved %s (%d SimU rows, %d GLOBIOM LU rows)",
                simu_rds, nrow(simu_summary), nrow(globiom_lu)))
