##### PASTURE p07: join EPIC Grassland yield and soil/fertilizer parameters by simu_id x lum_class

n_before <- nrow(temp_pasture)
temp_pasture <- merge(
  temp_pasture,
  EPIC_grass_params,
  by = c("simu_id", "lum_class"),
  all.x = TRUE
)
if (nrow(temp_pasture) != n_before) {
  stop(sprintf("[p07] Cardinality violation joining EPIC_grass_params (%d -> %d rows).",
               n_before, nrow(temp_pasture)))
}

req_epic_cols <- c(
  "yldf_t_dm_ha", "ocpd_t_c_ha", "docpd_t_c_ha_yr", "nfert_kg_ha",
  "fco_kg_c_ha", "rsdc_kg_c_ha", "nfert_org_est_kg_ha", "nfert_synth_est_kg_ha"
)
temp_pasture[, epic_imputed := Reduce(`|`, lapply(.SD, is.na)), .SDcols = req_epic_cols]
n_imp       <- sum(temp_pasture$epic_imputed)
imp_area_ha <- sum(temp_pasture$area_ha[temp_pasture$epic_imputed])
imp_share   <- imp_area_ha / sum(temp_pasture$area_ha)

if (n_imp > 0L) {
  ctry_means <- temp_pasture[, .(
    yldf_c                  = wm_safe(yldf_t_dm_ha, area_ha),
    ocpd_c                  = wm_safe(ocpd_t_c_ha, area_ha),
    docpd_c                 = wm_safe(docpd_t_c_ha_yr, area_ha),
    nfert_c                 = wm_safe(nfert_kg_ha, area_ha),
    fco_c                   = wm_safe(fco_kg_c_ha, area_ha),
    rsdc_c                  = wm_safe(rsdc_kg_c_ha, area_ha),
    nfert_org_est_kg_ha_c   = wm_safe(nfert_org_est_kg_ha, area_ha),
    nfert_synth_est_kg_ha_c = wm_safe(nfert_synth_est_kg_ha, area_ha),
    grazing_mode_c          = { gm <- grazing_mode[!is.na(grazing_mode)]; if (length(gm) > 0L) gm[1L] else NA_character_ }
  ), by = lum_class]

  temp_pasture <- merge(temp_pasture, ctry_means, by = "lum_class", all.x = TRUE)
  temp_pasture <- merge(temp_pasture, epic_eu_means, by = "lum_class", all.x = TRUE)
  temp_pasture <- merge(temp_pasture, lum_grass_legend[, .(lum_class = as.integer(lum_class), grazing_mode_leg = grazing_mode)], by = "lum_class", all.x = TRUE)

  temp_pasture[epic_imputed == TRUE, `:=`(
    yldf_t_dm_ha          = data.table::fcoalesce(yldf_t_dm_ha, yldf_c, yldf_eu),
    ocpd_t_c_ha           = data.table::fcoalesce(ocpd_t_c_ha, ocpd_c, ocpd_eu),
    docpd_t_c_ha_yr       = data.table::fcoalesce(docpd_t_c_ha_yr, docpd_c, docpd_eu),
    nfert_kg_ha           = data.table::fcoalesce(nfert_kg_ha, nfert_c, nfert_eu),
    fco_kg_c_ha           = data.table::fcoalesce(fco_kg_c_ha, fco_c, fco_eu),
    rsdc_kg_c_ha          = data.table::fcoalesce(rsdc_kg_c_ha, rsdc_c, rsdc_eu),
    nfert_org_est_kg_ha   = data.table::fcoalesce(nfert_org_est_kg_ha, nfert_org_est_kg_ha_c, nfert_org_est_kg_ha_eu),
    nfert_synth_est_kg_ha = data.table::fcoalesce(nfert_synth_est_kg_ha, nfert_synth_est_kg_ha_c, nfert_synth_est_kg_ha_eu),
    grazing_mode          = data.table::fcoalesce(grazing_mode, grazing_mode_c, grazing_mode_leg)
  )]

  drop_tmp <- grep("_(c|eu|leg)$", names(temp_pasture), value = TRUE)
  temp_pasture[, (drop_tmp) := NULL]

  curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
    stage = "p07_load_epic", nuts0_id = curr_nuts0, year = curr_year,
    kind = "epic_missing_simuid",
    requested = "exact (simu_id, lum_class) EPIC parameters",
    used = if (nrow(ctry_means) > 0L) "country_lum_mean (with EU fallback)" else "eu_lum_mean",
    affected_share = imp_share,
    reason = sprintf("%d of %d rows (%.1f ha) missing simu_id in EPIC Grassland tables", n_imp, n_before, imp_area_ha)
  )
}

temp_pasture[, forage_dm_t := area_ha * yldf_t_dm_ha]

assert_contract(
  temp_pasture, sprintf("p07/%s_%s/temp_pasture", curr_nuts0, curr_year),
  req_cols     = c("grid_id", "lum_class", "area_ha", "yldf_t_dm_ha", "forage_dm_t", "docpd_t_c_ha_yr", "nfert_synth_est_kg_ha"),
  key_cols     = c("grid_id", "lum_class"),
  non_neg_cols = c("area_ha", "yldf_t_dm_ha", "forage_dm_t", "nfert_synth_est_kg_ha")
)

curr_ledger[[length(curr_ledger) + 1L]] <- new_ledger_entry(
  "p07_epic_grass", curr_nuts0, curr_year, "pasture_area_ha", "ha",
  sum(temp_pasture$area_ha), start_area_ha,
  sprintf("EPIC imputed area share = %.3f%%", 100 * imp_share)
)
curr_ledger[[length(curr_ledger) + 1L]] <- new_ledger_entry(
  "p07_epic_grass", curr_nuts0, curr_year, "forage_dm_t", "t DM",
  sum(temp_pasture$forage_dm_t), sum(temp_pasture$forage_dm_t),
  sprintf("Mean yldf_t_dm_ha = %.2f t DM/ha", sum(temp_pasture$forage_dm_t) / sum(temp_pasture$area_ha))
)
message(sprintf("  [p07] Forage DM = %.0f t (mean %.2f t DM/ha; EPIC imputed %.2f%% area).",
                sum(temp_pasture$forage_dm_t),
                sum(temp_pasture$forage_dm_t) / sum(temp_pasture$area_ha),
                100 * imp_share))

tot_a_p07  <- sum(temp_pasture$area_ha)
tot_dm_p07 <- sum(temp_pasture$forage_dm_t)
a_26   <- sum(temp_pasture[lum_class == 26L]$area_ha)
dm_26  <- sum(temp_pasture[lum_class == 26L]$forage_dm_t)
a_4012 <- sum(temp_pasture[lum_class == 4012L]$area_ha)
dm_4012 <- sum(temp_pasture[lum_class == 4012L]$forage_dm_t)
a_4013 <- sum(temp_pasture[lum_class == 4013L]$area_ha)
dm_4013 <- sum(temp_pasture[lum_class == 4013L]$forage_dm_t)
if (a_26 + a_4012 + a_4013 > 0) {
  message(sprintf(
    "  [p07] Extended grass classes: LUM 26=%.0f ha (%.1f%%) / %.0f t DM | LUM 4012 [proxy LUM 17]=%.0f ha (%.1f%%) / %.0f t DM | LUM 4013 [proxy LUM 18]=%.0f ha (%.1f%%) / %.0f t DM",
    a_26, 100 * a_26 / max(tot_a_p07, 1e-9), dm_26,
    a_4012, 100 * a_4012 / max(tot_a_p07, 1e-9), dm_4012,
    a_4013, 100 * a_4013 / max(tot_a_p07, 1e-9), dm_4013
  ))
}
if (a_4012 + a_4013 > 0) {
  curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
    stage = "p07_load_epic", nuts0_id = curr_nuts0, year = curr_year,
    kind = "epic_grass_proxy_mapping",
    requested = "Native EPIC parameters for LUM 4012 (C1) and 4013 (C2)",
    used = "4012->LUM 17 (Tier 3 Mod), 4013->LUM 18 (Tier 4 Ext, synth N=0)",
    affected_share = (a_4012 + a_4013) / max(tot_a_p07, 1e-9),
    reason = sprintf("4012: %.0f ha / %.0f t DM; 4013: %.0f ha / %.0f t DM (%.2f%% of perm. pasture DM %.0f t)",
                     a_4012, dm_4012, a_4013, dm_4013,
                     100 * (dm_4012 + dm_4013) / max(tot_dm_p07, 1e-9), tot_dm_p07)
  )
}

## Optional v1.1 arable-fodder carrying capacity (OthAgr + EPIC mown grass + EW-MFA MF1221 cap)
if (exists("INCLUDE_ARABLE_FODDER", inherits = TRUE) && isTRUE(INCLUDE_ARABLE_FODDER)) {
  env_crop_pq <- Sys.getenv("CROPLAND_ALLOC_PARQUET", "")
  crop_alloc_pq <- if (exists("CROPLAND_ALLOC_PARQUET", inherits = TRUE) &&
                       !is.null(CROPLAND_ALLOC_PARQUET) &&
                       nzchar(CROPLAND_ALLOC_PARQUET)) {
    CROPLAND_ALLOC_PARQUET
  } else if (nzchar(env_crop_pq)) {
    env_crop_pq
  } else {
    file.path(get_output_dir(), PASTURE_RESULT_TAG, "aggregated",
              sprintf("%s_cropland_alloc.parquet", PASTURE_RESULT_TAG))
  }
  if (!file.exists(crop_alloc_pq)) {
    curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
      stage = "p07_arable_fodder", nuts0_id = curr_nuts0, year = curr_year,
      kind = "arable_fodder_cropland_missing",
      requested = sprintf("Cropland OthAgr Parquet (%s)", basename(crop_alloc_pq)),
      used = "permanent grassland only (LUM 15-25)",
      affected_share = 0,
      reason = "Cropland allocation Parquet not found; run cropland (main.R) before pasture"
    )
  } else {
    oth <- data.table::as.data.table(arrow::read_parquet(
      crop_alloc_pq,
      col_select = c("nuts0_id", "year", "grid_id", "crop_code", "mgmt_class", "area_km2")
    ))
    oth <- oth[as.character(nuts0_id) == curr_nuts0 &
               as.character(year) == curr_year &
               crop_code == "OthAgr" &
               !is.na(area_km2) & area_km2 > 0]
    if (nrow(oth) > 0L) {
      oth[, grid_id := as.character(grid_id)]
      oth <- merge(oth, curr_grid[, .(grid_id, x_laea_m, y_laea_m, simu_id, nuts2_id)],
                   by = "grid_id", all.x = FALSE)
      if (nrow(oth) > 0L) {
        mgmt_chr <- as.character(oth$mgmt_class)
        oth[, ref_lum := data.table::fifelse(
          mgmt_chr %in% c("M1.rf", "M2.rf"), 22L,
          data.table::fifelse(mgmt_chr == "M3.rf", 21L,
            data.table::fifelse(mgmt_chr == "M4.rf", 20L,
              data.table::fifelse(mgmt_chr %in% c("M5.rf", "M5.ir"), 19L, 21L)
            )
          )
        )]
        epic_mown <- unique(EPIC_grass_params[lum_class %in% 19:22, .(simu_id, ref_lum = lum_class, yldf_mown = yldf_t_dm_ha)])
        oth <- merge(oth, epic_mown, by = c("simu_id", "ref_lum"), all.x = TRUE)
        if (any(is.na(oth$yldf_mown))) {
          ctry_mown <- temp_pasture[lum_class %in% 19:22, .(yldf_cm = wm_safe(yldf_t_dm_ha, area_ha)), by = .(ref_lum = lum_class)]
          eu_mown   <- epic_eu_means[lum_class %in% 19:22, .(ref_lum = lum_class, yldf_em = yldf_eu)]
          oth <- merge(oth, ctry_mown, by = "ref_lum", all.x = TRUE)
          oth <- merge(oth, eu_mown,   by = "ref_lum", all.x = TRUE)
          oth[is.na(yldf_mown), yldf_mown := data.table::fcoalesce(yldf_cm, yldf_em, 3.0)]
          oth[, c("yldf_cm", "yldf_em") := NULL]
        }
        fod_cell <- oth[, .(
          oth_area_ha = sum(as.numeric(area_km2) * 100),
          raw_dm_t    = sum(as.numeric(area_km2) * 100 * as.numeric(yldf_mown))
        ), by = .(grid_id, x_laea_m, y_laea_m, simu_id, nuts2_id)]
        fod_cell[, yldf_mown_cell := data.table::fifelse(oth_area_ha > 0, raw_dm_t / oth_area_ha, 0)]

        ## Weight OthAgr cells by Storm CAPRI FARA + ROOF share of arable residual crops
        ## (permanent crops CITR/FRUI/OLIV/VINY excluded so arable fodder is not suppressed in Med. countries)
        storm_fod_applied <- FALSE
        mean_w_fod <- 1.0
        storm_prior_path <- if (exists("STORM_PRIOR_FILE", inherits = TRUE) &&
                                !is.null(STORM_PRIOR_FILE) &&
                                nzchar(STORM_PRIOR_FILE)) {
          as.character(STORM_PRIOR_FILE)[1L]
        } else if (exists("prior_dir", inherits = TRUE) && !is.null(prior_dir) &&
                   nzchar(prior_dir) && dir.exists(prior_dir)) {
          p_cands <- sort(list.files(prior_dir, full.names = TRUE))
          p_cands <- p_cands[!grepl("\\.(ovr|qml|aux|xml|yaml|json|csv|txt)$", p_cands, ignore.case = TRUE)]
          p_yr <- p_cands[grepl(as.character(curr_year), basename(p_cands))]
          if (length(p_yr) == 1L) p_yr[1L] else NA_character_
        } else {
          NA_character_
        }

        if (!is.na(storm_prior_path) && nzchar(storm_prior_path) && file.exists(storm_prior_path)) {
          sb_path <- if (exists("storm_prior_bands_csv", inherits = TRUE) &&
                         !is.null(storm_prior_bands_csv) &&
                         file.exists(storm_prior_bands_csv)) {
            storm_prior_bands_csv
          } else {
            "codes/support/dictionaries/storm_prior_bands.csv"
          }
          storm_bands_tbl <- load_lookup_csv(sb_path, req_cols = c("band_index", "capri_band_code"), key_cols = "band_index")
          fod_codes     <- c("FARA", "ROOF")
          non_fod_codes <- c("INDU", "TOBA", "VEGE")
          use_bands     <- storm_bands_tbl[capri_band_code %in% c(fod_codes, non_fod_codes)][order(band_index)]

          storm_src <- if (exists(".stage_local_lum_cache", mode = "function")) .stage_local_lum_cache(storm_prior_path) else storm_prior_path
          pr_r <- read_geo_raster(storm_src, expected_crs = "EPSG:3035", expected_res = NULL, label = "Storm_CAPRI_fodder_priors")
          pr_sub <- pr_r[[use_bands$band_index]]
          ext_fod <- terra::ext(
            min(fod_cell$x_laea_m + 500) - 2000, max(fod_cell$x_laea_m + 500) + 2000,
            min(fod_cell$y_laea_m + 500) - 2000, max(fod_cell$y_laea_m + 500) + 2000
          )
          pr_crop <- terra::crop(pr_sub, ext_fod)
          pr_ext <- data.table::as.data.table(terra::extract(pr_crop, as.matrix(fod_cell[, .(x_laea_m + 500, y_laea_m + 500)])))
          rm(pr_crop, pr_sub, pr_r)
          if ("ID" %in% names(pr_ext)) pr_ext[, ID := NULL]
          data.table::setnames(pr_ext, seq_len(nrow(use_bands)), as.character(use_bands$capri_band_code))

          fod_present     <- intersect(fod_codes, names(pr_ext))
          non_fod_present <- intersect(non_fod_codes, names(pr_ext))
          fod_p <- if (length(fod_present) > 0L) rowSums(as.matrix(pr_ext[, ..fod_present]), na.rm = TRUE) / 1000 else rep(0, nrow(fod_cell))
          non_p <- if (length(non_fod_present) > 0L) rowSums(as.matrix(pr_ext[, ..non_fod_present]), na.rm = TRUE) / 1000 else rep(0, nrow(fod_cell))
          oth_p <- fod_p + non_p

          w_fod <- data.table::fifelse(oth_p > 0, fod_p / oth_p, NA_real_)
          if (any(is.na(w_fod))) {
            ctry_w <- wm_safe(w_fod, fod_cell$oth_area_ha)
            if (is.na(ctry_w) || !is.finite(ctry_w)) {
              ctry_w <- 1.0
              curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
                stage = "p07_arable_fodder", nuts0_id = curr_nuts0, year = curr_year,
                kind = "arable_fodder_storm_prior_zero",
                requested = "Storm CAPRI FARA+ROOF share across OthAgr cells",
                used = "uniform OthAgr weighting (w_fod = 1.0)",
                affected_share = 1.0,
                reason = "Country has zero Storm CAPRI arable residual prior values across OthAgr cells"
              )
            }
            w_fod[is.na(w_fod)] <- ctry_w
          }
          mean_w_fod <- wm_safe(w_fod, fod_cell$oth_area_ha)
          if (is.na(mean_w_fod)) mean_w_fod <- 1.0
          fod_cell[, w_fod := w_fod]
          storm_fod_applied <- TRUE
        } else {
          fod_cell[, w_fod := 1.0]
          curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
            stage = "p07_arable_fodder", nuts0_id = curr_nuts0, year = curr_year,
            kind = "arable_fodder_storm_prior_missing",
            requested = "Storm CAPRI prior raster for FARA+ROOF weighting",
            used = "uniform OthAgr weighting (w_fod = 1.0)",
            affected_share = 1.0,
            reason = "Storm prior raster not found for target year; using uniform OthAgr weights"
          )
        }

        perm_cell <- temp_pasture[, .(perm_ha = sum(area_ha)), by = grid_id]
        fod_cell <- merge(fod_cell, perm_cell, by = "grid_id", all.x = TRUE)
        fod_cell[is.na(perm_ha), perm_ha := 0]
        fod_cell[, cap_ha := pmin(oth_area_ha, pmax(0, 100 - perm_ha))]
        fod_cell <- fod_cell[cap_ha > 0 & yldf_mown_cell > 0]

        if (nrow(fod_cell) > 0L) {
          tot_cap_ha <- sum(fod_cell$cap_ha)
          tot_oth_ha <- sum(fod_cell$oth_area_ha)

          ## National arable fodder area target: Eurostat apro_cpsh1 G0000 with Q0000 fallow reservation
          es_fod_ha <- if (exists("curr_eurostat_fodder", inherits = TRUE) &&
                           nrow(curr_eurostat_fodder) > 0L &&
                           "eurostat_fodder_ha" %in% names(curr_eurostat_fodder)) {
            as.numeric(curr_eurostat_fodder$eurostat_fodder_ha[1L])
          } else {
            NA_real_
          }
          es_fallow_ha <- if (exists("curr_eurostat_fodder", inherits = TRUE) &&
                              nrow(curr_eurostat_fodder) > 0L &&
                              "eurostat_fallow_ha" %in% names(curr_eurostat_fodder)) {
            as.numeric(curr_eurostat_fodder$eurostat_fallow_ha[1L])
          } else {
            NA_real_
          }
          fallow_res_ha <- if (!is.na(es_fallow_ha) && is.finite(es_fallow_ha) && es_fallow_ha > 0) es_fallow_ha else 0

          if (!is.na(es_fod_ha) && is.finite(es_fod_ha) && es_fod_ha > 0) {
            max_avail_ha <- max(0, tot_cap_ha - fallow_res_ha)
            target_fod_ha <- min(es_fod_ha, max_avail_ha)
            if (es_fod_ha > max_avail_ha + 1e-3) {
              curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
                stage = "p07_arable_fodder", nuts0_id = curr_nuts0, year = curr_year,
                kind = "arable_fodder_capped_by_fallow_room",
                requested = sprintf("%.1f ha (Eurostat G0000)", es_fod_ha),
                used = sprintf("%.1f ha (cap %.1f - fallow %.1f)", target_fod_ha, tot_cap_ha, fallow_res_ha),
                affected_share = (es_fod_ha - target_fod_ha) / es_fod_ha,
                reason = "Eurostat G0000 exceeded unassigned cropland capacity after reserving Q0000 fallow"
              )
            }
          } else {
            target_fod_ha <- sum(fod_cell$cap_ha * fod_cell$w_fod)
            curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
              stage = "p07_arable_fodder", nuts0_id = curr_nuts0, year = curr_year,
              kind = "arable_fodder_eurostat_g0000_missing",
              requested = "Eurostat apro_cpsh1 G0000 arable fodder area",
              used = sprintf("%.1f ha (Storm-weighted OthAgr fallback)", target_fod_ha),
              affected_share = 1.0,
              reason = "Eurostat G0000 unavailable; used Storm-weighted OthAgr area"
            )
          }

          ## Exact water-filling spatial allocation onto cap_ha weighted by pmax(w_fod, 1e-3)
          fod_cell[, w_alloc := pmax(w_fod, 1e-3)]
          fod_cell[, alloc_ha := 0]
          if (target_fod_ha > 0) {
            rem <- min(target_fod_ha, tot_cap_ha)
            active <- rep(TRUE, nrow(fod_cell))
            for (iter in seq_len(30L)) {
              if (rem <= 1e-6 || !any(active)) break
              w_act <- fod_cell$w_alloc[active] * fod_cell$cap_ha[active]
              w_sum <- sum(w_act)
              if (w_sum <= 0) break
              prop <- fod_cell$alloc_ha[active] + rem * (w_act / w_sum)
              cap_act <- fod_cell$cap_ha[active]
              hit <- prop >= cap_act - 1e-9
              if (!any(hit)) {
                fod_cell$alloc_ha[active] <- prop
                rem <- 0
                break
              }
              act_idx <- which(active)
              hit_idx <- act_idx[hit]
              rem <- rem - sum(cap_act[hit] - fod_cell$alloc_ha[hit_idx])
              fod_cell$alloc_ha[hit_idx] <- cap_act[hit]
              active[hit_idx] <- FALSE
            }
          }

          fod_cell <- fod_cell[alloc_ha > 1e-6]
          if (nrow(fod_cell) > 0L) {
            tot_alloc_ha <- sum(fod_cell$alloc_ha)
            raw_tot_dm   <- sum(fod_cell$alloc_ha * fod_cell$yldf_mown_cell)
            raw_mean_yld <- raw_tot_dm / tot_alloc_ha

            mfa_fod_val <- if (exists("curr_eurostat_mfa", inherits = TRUE) &&
                               nrow(curr_eurostat_mfa) > 0L &&
                               "mfa_fodder_crops_dm_t" %in% names(curr_eurostat_mfa)) {
              as.numeric(curr_eurostat_mfa$mfa_fodder_crops_dm_t[1L])
            } else {
              NA_real_
            }
            lum19_sub <- EPIC_grass_params[lum_class == 19L & simu_id %in% unique(curr_grid$simu_id)]
            q99_lum19 <- if (nrow(lum19_sub) > 0L) {
              as.numeric(stats::quantile(lum19_sub$yldf_t_dm_ha, 0.99, na.rm = TRUE))
            } else {
              12.0
            }
            if (!is.finite(q99_lum19) || q99_lum19 <= 0) q99_lum19 <- 12.0

            if (!is.na(mfa_fod_val) && is.finite(mfa_fod_val) && mfa_fod_val > 0) {
              target_dm_t     <- min(mfa_fod_val, tot_alloc_ha * max(12.0, q99_lum19))
              target_mean_yld <- target_dm_t / tot_alloc_ha
            } else {
              target_mean_yld <- raw_mean_yld
              target_dm_t     <- raw_tot_dm
              curr_fallbacks[[length(curr_fallbacks) + 1L]] <- new_fallback_entry(
                stage = "p07_arable_fodder", nuts0_id = curr_nuts0, year = curr_year,
                kind = "arable_fodder_mfa_missing",
                requested = "Eurostat EW-MFA MF1221 fodder crops DM target",
                used = sprintf("native EPIC mown yield %.2f t DM/ha", target_mean_yld),
                affected_share = 1.0,
                reason = "MF1221 missing/NA; retained native EPIC mown-grass yield without artificial floor"
              )
            }

            ## Option B dynamic empirical cell-level yield cap + water-filling redistribution
            cell_yld_cap <- max(1.5 * target_mean_yld, q99_lum19)
            yld_alloc <- rep(0, nrow(fod_cell))
            rem_dm <- min(target_dm_t, tot_alloc_ha * cell_yld_cap)
            act <- rep(TRUE, nrow(fod_cell))
            for (iter_y in seq_len(30L)) {
              if (rem_dm <= 1e-4 || !any(act)) break
              w_dm <- fod_cell$alloc_ha[act] * fod_cell$yldf_mown_cell[act]
              w_dm_sum <- sum(w_dm)
              if (w_dm_sum <= 0) break
              scale_step <- rem_dm / w_dm_sum
              prop_yld <- yld_alloc[act] + fod_cell$yldf_mown_cell[act] * scale_step
              hit <- prop_yld >= cell_yld_cap - 1e-9
              if (!any(hit)) {
                yld_alloc[act] <- prop_yld
                rem_dm <- 0
                break
              }
              act_idx <- which(act)
              hit_idx <- act_idx[hit]
              rem_dm <- rem_dm - sum(fod_cell$alloc_ha[hit_idx] * (cell_yld_cap - yld_alloc[hit_idx]))
              yld_alloc[hit_idx] <- cell_yld_cap
              act[hit_idx] <- FALSE
            }
            fod_cell[, yld_alloc_cell := yld_alloc]
            yld_scale <- if (raw_mean_yld > 0) (sum(fod_cell$alloc_ha * fod_cell$yld_alloc_cell) / tot_alloc_ha) / raw_mean_yld else 1.0

            fodder_dt <- fod_cell[, .(
              grid_id               = grid_id,
              x_laea_m              = x_laea_m,
              y_laea_m              = y_laea_m,
              simu_id               = simu_id,
              nuts2_id              = nuts2_id,
              lum_class             = 99L,
              area_ha               = alloc_ha,
              area_km2              = alloc_ha / 100,
              yldf_t_dm_ha          = yld_alloc_cell,
              forage_dm_t           = alloc_ha * yld_alloc_cell,
              ocpd_t_c_ha           = NA_real_,
              docpd_t_c_ha_yr       = NA_real_,
              nfert_kg_ha           = NA_real_,
              fco_kg_c_ha           = NA_real_,
              rsdc_kg_c_ha          = NA_real_,
              nfert_org_est_kg_ha   = NA_real_,
              nfert_synth_est_kg_ha = NA_real_,
              grazing_mode          = "arable_fodder",
              epic_imputed          = FALSE
            )]
            fodder_dt <- fodder_dt[area_ha > 0 & forage_dm_t > 0]
            if (nrow(fodder_dt) > 0L) {
              temp_pasture <- data.table::rbindlist(list(temp_pasture, fodder_dt), use.names = TRUE, fill = TRUE)
              assert_contract(
                temp_pasture, sprintf("p07/%s_%s/temp_pasture_with_fodder", curr_nuts0, curr_year),
                req_cols     = c("grid_id", "lum_class", "area_ha", "yldf_t_dm_ha", "forage_dm_t"),
                key_cols     = c("grid_id", "lum_class"),
                non_neg_cols = c("area_ha", "yldf_t_dm_ha", "forage_dm_t")
              )
              fod_ha <- sum(fodder_dt$area_ha)
              fod_dm <- sum(fodder_dt$forage_dm_t)
              rem_ha <- tot_oth_ha - fod_ha
              curr_ledger[[length(curr_ledger) + 1L]] <- new_ledger_entry(
                "p07_arable_fodder", curr_nuts0, curr_year, "arable_fodder_area_ha", "ha",
                fod_ha, target_fod_ha,
                sprintf("es_g0000=%.1f ha, fallow=%.1f ha, rem=%.1f ha, storm_w=%.4f (%d cells)",
                        ifelse(!is.na(es_fod_ha), es_fod_ha, NA_real_), fallow_res_ha, rem_ha, mean_w_fod, nrow(fodder_dt))
              )
              curr_ledger[[length(curr_ledger) + 1L]] <- new_ledger_entry(
                "p07_arable_fodder", curr_nuts0, curr_year, "arable_fodder_dm_t", "t DM",
                fod_dm, fod_dm,
                sprintf("mean_yld=%.2f t DM/ha (cell_cap=%.2f, q99_lum19=%.2f, yld_scale=%.3f, MF1221=%.0f t DM)",
                        fod_dm / fod_ha, cell_yld_cap, q99_lum19, yld_scale, ifelse(is.na(mfa_fod_val), NA_real_, mfa_fod_val))
              )
              message(sprintf("  [p07] Arable fodder (lum=99): +%.1f ha (ES G0000=%.1f), +%.0f t DM (%.2f t DM/ha, cap=%.2f).",
                              fod_ha, ifelse(is.na(es_fod_ha), NA_real_, es_fod_ha), fod_dm, fod_dm / fod_ha, cell_yld_cap))
            }
          }
        }
      }
    }
  }
}
