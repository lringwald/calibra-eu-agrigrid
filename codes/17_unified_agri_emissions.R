#!/usr/bin/env Rscript
##### CODE 17: Unified Agricultural Emissions (Cropland + Pasture/Livestock)
##### Joins 1 km cropland derived GHG (mineral SOC CO2 + synthetic N2O) with
##### 1 km pasture/livestock GHG (enteric/manure CH4 + N2O + synthetic N2O + mineral SOC CO2).
##### Exports unified 1 km Parquet, country x year CSV summary, and 5 verified EU 1 km COGs
##### including both agri_ghg_total_co2e_t and agri_ghg_ex_soc_co2e_t (non-CO2 only).

if (!exists("assert_contract", mode = "function")) {
  source("./codes/support/fun_contracts.R")
}
if (!exists("compute_cropland_ghg_dt", mode = "function")) {
  source("./codes/support/fun_agri_ghg.R")
}

.parse_xy_from_grid_id <- function(dt) {
  if (!all(c("x_laea_m", "y_laea_m") %in% names(dt))) {
    dt[, `:=`(
      x_laea_m = suppressWarnings(as.numeric(sub("^1kmE(-?[0-9]+)N(-?[0-9]+)$", "\\1", grid_id))) * 1000,
      y_laea_m = suppressWarnings(as.numeric(sub("^1kmE(-?[0-9]+)N(-?[0-9]+)$", "\\2", grid_id))) * 1000
    )]
  }
  dt
}

.coalesce_num <- function(x) {
  v <- as.numeric(x)
  data.table::fifelse(is.na(v), 0, v)
}

build_unified_agri_emissions <- function(out_root, run_id, gwp_version = "AR6",
                                         constants_csv = "codes/support/dictionaries/pasture_reference_constants.csv") {
  consts <- load_agri_ghg_constants(constants_csv)
  gwp    <- resolve_agri_gwp(gwp_version, consts)
  gwp_n2o <- unname(gwp[["n2o"]])

  agg_dir <- file.path(out_root, "aggregated")
  rep_dir <- file.path(out_root, "report")
  ras_dir <- file.path(out_root, "raster_res", "1km")
  dir.create(agg_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(rep_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(ras_dir, recursive = TRUE, showWarnings = FALSE)

  crop_pq <- file.path(agg_dir, sprintf("%s_cropland_alloc.parquet", run_id))
  past_pq <- file.path(agg_dir, sprintf("%s_pasture_cell_all.parquet", run_id))
  if (!file.exists(crop_pq)) stop(sprintf("[17_unified_agri] Missing cropland Parquet: %s", crop_pq), call. = FALSE)
  if (!file.exists(past_pq)) stop(sprintf("[17_unified_agri] Missing pasture Parquet: %s", past_pq), call. = FALSE)
  check_file_hydrated(crop_pq, check_magic = TRUE)
  check_file_hydrated(past_pq, check_magic = TRUE)

  crop_manifest_path <- file.path(out_root, "cropland_run_manifest.json")
  past_manifest_path <- file.path(out_root, "pasture_run_manifest.json")
  upstream_manifests <- list()
  gwp_req <- toupper(gwp_version)
  gwp_seen <- character()
  for (mp_name in c("cropland", "pasture")) {
    mp_path <- if (mp_name == "cropland") crop_manifest_path else past_manifest_path
    if (file.exists(mp_path) && requireNamespace("jsonlite", quietly = TRUE)) {
      m_obj <- tryCatch(jsonlite::read_json(mp_path), error = function(e) NULL)
      if (!is.null(m_obj)) {
        m_gwp <- if (!is.null(m_obj$config$GWP_VERSION) && nzchar(as.character(m_obj$config$GWP_VERSION)[1L])) {
          toupper(as.character(m_obj$config$GWP_VERSION)[1L])
        } else NA_character_
        if (!is.na(m_gwp)) {
          if (!identical(m_gwp, gwp_req)) {
            stop(sprintf("[17_unified_agri] %s manifest GWP_VERSION='%s' conflicts with requested gwp_version='%s'.",
                         mp_name, m_gwp, gwp_req), call. = FALSE)
          }
          gwp_seen[mp_name] <- m_gwp
        }
        upstream_manifests[[mp_name]] <- list(
          path       = mp_path,
          run_id     = m_obj$run_id %||% NA_character_,
          git_commit = m_obj$git_commit %||% NA_character_,
          gwp_version = m_gwp
        )
      }
    }
  }
  if (length(gwp_seen) == 2L && !identical(unname(gwp_seen[1L]), unname(gwp_seen[2L]))) {
    stop(sprintf("[17_unified_agri] Cropland (%s) and Pasture (%s) manifests disagree on GWP_VERSION.",
                 gwp_seen["cropland"], gwp_seen["pasture"]), call. = FALSE)
  }

  crop_dt <- data.table::as.data.table(arrow::read_parquet(crop_pq))
  crop_dt[, `:=`(
    grid_id  = as.character(grid_id),
    nuts0_id = as.character(nuts0_id),
    year     = as.character(year)
  )]
  .parse_xy_from_grid_id(crop_dt)

  req_crop_ghg <- c("co2_soc_t", "n2o_synth_fert_total_t", "ghg_cropland_ex_soc_co2e_t", "ghg_cropland_co2e_t")
  if (!all(req_crop_ghg %in% names(crop_dt))) {
    compute_cropland_ghg_dt(crop_dt, gwp_version = gwp_version, consts = consts)
  }

  crop_cell <- crop_dt[
    crop_code != "OthAgr" & !is.na(area_ha) & area_ha > 0,
    .(
      x_laea_m_c                  = x_laea_m[1L],
      y_laea_m_c                  = y_laea_m[1L],
      nuts0_id_c                  = nuts0_id[1L],
      cropland_area_ha            = sum(as.numeric(area_ha), na.rm = TRUE),
      cropland_co2_soc_t          = sum(.coalesce_num(co2_soc_t)),
      cropland_n2o_synth_fert_total_t = sum(.coalesce_num(n2o_synth_fert_total_t)),
      cropland_ghg_ex_soc_co2e_t  = sum(.coalesce_num(ghg_cropland_ex_soc_co2e_t)),
      cropland_ghg_co2e_t         = sum(.coalesce_num(ghg_cropland_co2e_t))
    ),
    by = .(grid_id, year)
  ]
  rm(crop_dt)

  past_dt <- data.table::as.data.table(arrow::read_parquet(past_pq))
  past_dt[, `:=`(
    grid_id  = as.character(grid_id),
    nuts0_id = as.character(nuts0_id),
    year     = as.character(year)
  )]
  .parse_xy_from_grid_id(past_dt)

  past_cell <- past_dt[, .(
    x_laea_m_p               = x_laea_m[1L],
    y_laea_m_p               = y_laea_m[1L],
    nuts0_id_p               = nuts0_id[1L],
    pasture_area_ha          = sum(.coalesce_num(area_ha)),
    pasture_ch4_total_t      = sum(.coalesce_num(ch4_enteric_t) + .coalesce_num(ch4_manure_mgt_t)),
    pasture_n2o_total_t      = sum(.coalesce_num(n2o_manure_mgt_total_t) + .coalesce_num(n2o_pasture_prp_total_t) +
                                     .coalesce_num(n2o_manure_applied_total_t) + .coalesce_num(n2o_synth_fert_total_t)),
    pasture_co2_soc_t        = sum(.coalesce_num(co2_soc_t)),
    pasture_ghg_ex_soc_co2e_t = sum(.coalesce_num(ghg_livestock_co2e_t) + gwp_n2o * .coalesce_num(n2o_synth_fert_total_t)),
    pasture_ghg_total_co2e_t = sum(.coalesce_num(ghg_total_co2e_t))
  ), by = .(grid_id, year)]
  rm(past_dt)

  ref_crop_tot     <- sum(crop_cell$cropland_ghg_co2e_t)
  ref_crop_tot_abs <- sum(abs(crop_cell$cropland_ghg_co2e_t))
  ref_crop_ex      <- sum(crop_cell$cropland_ghg_ex_soc_co2e_t)
  ref_crop_soc     <- sum(crop_cell$cropland_co2_soc_t)
  ref_crop_soc_abs <- sum(abs(crop_cell$cropland_co2_soc_t))
  ref_crop_n2o     <- sum(crop_cell$cropland_n2o_synth_fert_total_t)
  ref_past_tot     <- sum(past_cell$pasture_ghg_total_co2e_t)
  ref_past_tot_abs <- sum(abs(past_cell$pasture_ghg_total_co2e_t))
  ref_past_ex      <- sum(past_cell$pasture_ghg_ex_soc_co2e_t)
  ref_past_soc     <- sum(past_cell$pasture_co2_soc_t)
  ref_past_soc_abs <- sum(abs(past_cell$pasture_co2_soc_t))
  ref_past_n2o     <- sum(past_cell$pasture_n2o_total_t)
  ref_past_ch4     <- sum(past_cell$pasture_ch4_total_t)

  uni <- merge(crop_cell, past_cell, by = c("grid_id", "year"), all = TRUE)
  uni[, `:=`(
    x_laea_m = data.table::fcoalesce(as.numeric(x_laea_m_c), as.numeric(x_laea_m_p)),
    y_laea_m = data.table::fcoalesce(as.numeric(y_laea_m_c), as.numeric(y_laea_m_p)),
    nuts0_id = data.table::fcoalesce(as.character(nuts0_id_p), as.character(nuts0_id_c))
  )]
  uni[, c("x_laea_m_c", "y_laea_m_c", "nuts0_id_c", "x_laea_m_p", "y_laea_m_p", "nuts0_id_p") := NULL]

  fill_zero_cols <- c(
    "cropland_area_ha", "cropland_co2_soc_t", "cropland_n2o_synth_fert_total_t",
    "cropland_ghg_ex_soc_co2e_t", "cropland_ghg_co2e_t",
    "pasture_area_ha", "pasture_ch4_total_t", "pasture_n2o_total_t",
    "pasture_co2_soc_t", "pasture_ghg_ex_soc_co2e_t", "pasture_ghg_total_co2e_t"
  )
  for (fc in fill_zero_cols) {
    uni[is.na(get(fc)), (fc) := 0]
  }

  uni[, `:=`(
    agri_ch4_total_t        = pasture_ch4_total_t,
    agri_n2o_total_t        = cropland_n2o_synth_fert_total_t + pasture_n2o_total_t,
    agri_co2_soc_t          = cropland_co2_soc_t + pasture_co2_soc_t,
    agri_ghg_ex_soc_co2e_t  = cropland_ghg_ex_soc_co2e_t + pasture_ghg_ex_soc_co2e_t,
    agri_ghg_total_co2e_t   = cropland_ghg_co2e_t + pasture_ghg_total_co2e_t,
    gwp_version             = toupper(gwp_version),
    run_id                  = run_id
  )]

  assert_contract(
    uni, sprintf("17_unified_agri/%s", run_id),
    req_cols = c("grid_id", "x_laea_m", "y_laea_m", "nuts0_id", "year",
                 "agri_ch4_total_t", "agri_n2o_total_t", "agri_co2_soc_t",
                 "agri_ghg_ex_soc_co2e_t", "agri_ghg_total_co2e_t"),
    key_cols = c("grid_id", "year"),
    non_neg_cols = c("cropland_area_ha", "pasture_area_ha", "agri_ch4_total_t",
                     "agri_n2o_total_t", "agri_ghg_ex_soc_co2e_t")
  )

  chk <- function(got, exp, label) {
    rel <- abs(got - exp) / max(abs(exp), 1e-9)
    if (rel > 1e-9) {
      stop(sprintf("[17_unified_agri] Conservation check failed on %s: got=%.6f expected=%.6f (rel=%.3e)",
                   label, got, exp, rel), call. = FALSE)
    }
  }
  chk(sum(uni$agri_ghg_total_co2e_t),       ref_crop_tot + ref_past_tot, "agri_ghg_total_co2e_t")
  chk(sum(abs(uni$cropland_ghg_co2e_t)),    ref_crop_tot_abs,            "abs(cropland_ghg_co2e_t)")
  chk(sum(abs(uni$pasture_ghg_total_co2e_t)), ref_past_tot_abs,          "abs(pasture_ghg_total_co2e_t)")
  chk(sum(uni$agri_ghg_ex_soc_co2e_t),      ref_crop_ex  + ref_past_ex,  "agri_ghg_ex_soc_co2e_t")
  chk(sum(uni$agri_co2_soc_t),              ref_crop_soc + ref_past_soc, "agri_co2_soc_t")
  chk(sum(abs(uni$cropland_co2_soc_t)),     ref_crop_soc_abs,            "abs(cropland_co2_soc_t)")
  chk(sum(abs(uni$pasture_co2_soc_t)),      ref_past_soc_abs,            "abs(pasture_co2_soc_t)")
  chk(sum(uni$agri_n2o_total_t),            ref_crop_n2o + ref_past_n2o, "agri_n2o_total_t")
  chk(sum(uni$agri_ch4_total_t),            ref_past_ch4,                "agri_ch4_total_t")

  yrs_str <- paste(sort(unique(uni$year)), collapse = ",")
  manifest_rel <- file.path(out_root, "cropland_run_manifest.json")
  if (!file.exists(manifest_rel)) manifest_rel <- file.path(out_root, "pasture_run_manifest.json")

  pq_out <- file.path(agg_dir, sprintf("%s_agri_ghg_unified_1km.parquet", run_id))
  save_parquet_atomic(uni, pq_out)
  write_output_sidecar(
    data_path     = pq_out,
    product_name  = "ibiom_agri_ghg_unified_1km",
    run_id        = run_id,
    year          = yrs_str,
    domain        = "agriculture_unified",
    spatial_meta  = list(crs_epsg = "EPSG:3035", grid_id_col = "grid_id", resolution_m = c(1000, 1000), n_rows = nrow(uni)),
    manifest_path = if (file.exists(manifest_rel)) manifest_rel else NULL
  )

  ctry_sum <- uni[, .(
    cropland_area_ha            = sum(cropland_area_ha),
    pasture_area_ha             = sum(pasture_area_ha),
    cropland_co2_soc_mt         = sum(cropland_co2_soc_t) / 1e6,
    cropland_n2o_total_kt       = sum(cropland_n2o_synth_fert_total_t) / 1e3,
    cropland_ghg_ex_soc_mt_co2e = sum(cropland_ghg_ex_soc_co2e_t) / 1e6,
    cropland_ghg_total_mt_co2e  = sum(cropland_ghg_co2e_t) / 1e6,
    pasture_ch4_total_kt        = sum(pasture_ch4_total_t) / 1e3,
    pasture_n2o_total_kt        = sum(pasture_n2o_total_t) / 1e3,
    pasture_co2_soc_mt          = sum(pasture_co2_soc_t) / 1e6,
    pasture_ghg_ex_soc_mt_co2e  = sum(pasture_ghg_ex_soc_co2e_t) / 1e6,
    pasture_ghg_total_mt_co2e   = sum(pasture_ghg_total_co2e_t) / 1e6,
    agri_ch4_total_kt           = sum(agri_ch4_total_t) / 1e3,
    agri_n2o_total_kt           = sum(agri_n2o_total_t) / 1e3,
    agri_co2_soc_mt             = sum(agri_co2_soc_t) / 1e6,
    agri_ghg_ex_soc_mt_co2e     = sum(agri_ghg_ex_soc_co2e_t) / 1e6,
    agri_ghg_total_mt_co2e      = sum(agri_ghg_total_co2e_t) / 1e6
  ), by = .(nuts0_id, year)]
  data.table::setorder(ctry_sum, year, nuts0_id)
  write_csv_atomic(ctry_sum, file.path(rep_dir, "agri_ghg_unified_by_country.csv"))

  band_specs <- list(
    list(col = "agri_ghg_total_co2e_t",  unit = "t CO2e/yr"),
    list(col = "agri_ghg_ex_soc_co2e_t", unit = "t CO2e/yr"),
    list(col = "agri_co2_soc_t",         unit = "t CO2/yr"),
    list(col = "agri_n2o_total_t",       unit = "t N2O/yr"),
    list(col = "agri_ch4_total_t",       unit = "t CH4/yr")
  )

  cog_paths <- character()
  for (yr in sort(unique(uni$year))) {
    u_yr <- uni[year == yr]
    for (bs in band_specs) {
      out_tif <- file.path(ras_dir, sprintf("%s_%s_europe_1km_%s.tif", run_id, bs$col, yr))
      r_u <- rasterize_and_write_cog(
        u_yr,
        value_cols          = bs$col,
        out_path            = out_tif,
        x_col               = "x_laea_m",
        y_col               = "y_laea_m",
        res                 = 1000,
        crs                 = "EPSG:3035",
        datatype            = "FLT4S",
        nodata              = -9999,
        overview_resampling = "AVERAGE",
        blocksize           = 256L,
        predictor           = "2",
        band_units          = bs$unit,
        verify_table        = u_yr,
        verify_cols         = bs$col,
        verify_rel_tol      = 1e-4
      )
      rt_u <- .get_last_cog_verify(out_tif)
      if (is.null(rt_u)) rt_u <- verify_raster_vs_table(out_tif, u_yr, extensive_cols = bs$col, rel_tol = 1e-4)
      ext_u <- terra::ext(r_u)
      write_output_sidecar(
        data_path    = out_tif,
        product_name = sprintf("ibiom_%s_europe_1km_cog", bs$col),
        run_id       = run_id,
        nuts0_id     = "EU",
        year         = yr,
        domain       = "agriculture_unified",
        spatial_meta = list(
          crs_epsg = "EPSG:3035", grid_id_col = "grid_id", resolution_m = c(1000, 1000),
          extent = c(ext_u[1], ext_u[3], ext_u[2], ext_u[4]),
          nrows = terra::nrow(r_u), ncols = terra::ncol(r_u),
          nodata = -9999, datatype = "FLT4S", layout = "COG", blocksize = 256L, predictor = 2L,
          overview_resampling = "AVERAGE"
        ),
        bands_df = data.frame(
          band_index = 1L, band_name = bs$col, layer_key = bs$col,
          unit = bs$unit, variable_type = "extensive", stringsAsFactors = FALSE
        ),
        validation_summary = list(raster_table_max_rel_diff = rt_u$max_rel_diff, worst_band = bs$col, status = "PASS"),
        manifest_path      = if (file.exists(manifest_rel)) manifest_rel else NULL
      )
      cog_paths <- c(cog_paths, out_tif)
      rm(r_u)
    }
  }

  if (requireNamespace("jsonlite", quietly = TRUE)) {
    gc_v <- safe_git_cmd("rev-parse", "HEAD")
    gb_v <- safe_git_cmd("rev-parse", "--abbrev-ref", "HEAD")
    uni_manifest <- list(
      run_id              = run_id,
      domain              = "agriculture_unified",
      created_utc         = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      gwp_version         = toupper(gwp_version),
      git_commit          = if (length(gc_v) > 0L) gc_v[1L] else NA_character_,
      git_branch          = if (length(gb_v) > 0L) gb_v[1L] else NA_character_,
      years               = sort(unique(uni$year)),
      n_rows              = nrow(uni),
      upstream_manifests  = upstream_manifests,
      conservation_status = "PASS",
      cogs                = basename(cog_paths)
    )
    write_lines_atomic(
      jsonlite::toJSON(uni_manifest, auto_unbox = TRUE, pretty = TRUE),
      file.path(out_root, "unified_agri_emissions_manifest.json")
    )
  }

  message(sprintf("  [17_unified_agri] Wrote unified Parquet (%d rows), country summary, and %d verified 1 km COGs (GWP=%s).",
                  nrow(uni), length(cog_paths), toupper(gwp_version)))
  invisible(list(parquet = pq_out, country_csv = file.path(rep_dir, "agri_ghg_unified_by_country.csv"), cogs = cog_paths, data = uni))
}

if (sys.nframe() == 0L) {
  suppressPackageStartupMessages({
    library(data.table)
    library(arrow)
    library(terra)
  })
  args <- commandArgs(trailingOnly = TRUE)
  out_root_arg <- ""
  run_id_arg   <- ""
  gwp_arg      <- ""
  i <- 1L
  while (i <= length(args)) {
    if (args[i] == "--out-root" && i < length(args)) {
      out_root_arg <- args[i + 1L]; i <- i + 2L
    } else if (args[i] == "--run-id" && i < length(args)) {
      run_id_arg <- args[i + 1L]; i <- i + 2L
    } else if (args[i] == "--gwp" && i < length(args)) {
      gwp_arg <- args[i + 1L]; i <- i + 2L
    } else {
      stop(sprintf("[17_unified_agri] Unknown or incomplete CLI argument: %s", args[i]), call. = FALSE)
    }
  }
  if (!nzchar(out_root_arg) || !nzchar(run_id_arg)) {
    if (!file.exists("user_config.R")) {
      stop("[17_unified_agri] Provide --out-root and --run-id or run in a directory with user_config.R.", call. = FALSE)
    }
    source("user_config.R")
    source("./codes/01_settings.R")
    if (!nzchar(out_root_arg)) out_root_arg <- file.path(get_output_dir(), RESULT_TAG)
    if (!nzchar(run_id_arg))   run_id_arg   <- RESULT_TAG
    if (!nzchar(gwp_arg))      gwp_arg      <- GWP_VERSION
  } else if (!nzchar(gwp_arg)) {
    gwp_arg <- Sys.getenv("GWP_VERSION", "AR6")
    if (!nzchar(gwp_arg)) gwp_arg <- "AR6"
  }
  build_unified_agri_emissions(out_root = out_root_arg, run_id = run_id_arg, gwp_version = gwp_arg)
}
