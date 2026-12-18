##### SUPPORT: prepare Eurostat apro_cpsh1 national arable fodder (G0000) & fallow (Q0000) priors
##### Saves eurostat_priors_nat_fodder.parquet (+ .csv + .parquet.json) under targets/pasture/

library(data.table)
library(eurostat)

if (!exists("INPUT_DIR")) {
  if (file.exists("user_config.R")) {
    source("user_config.R")
  } else {
    INPUT_DIR <- "P:/bnr/02_Data/_iBIOM/in_progress/accelerator_inputs/iBIOM_CropMapping_input"
    SHARED_INPUT_DIR <- INPUT_DIR
  }
  source("codes/support/fun_contracts.R")
  source("codes/01_settings.R")
  source("codes/support/fun_pasture_contracts.R")
}

country_lkp <- load_lookup_csv(country_lookup_csv, req_cols = c("nuts0_id", "in_eu28_lum"), key_cols = "nuts0_id")
eu28_codes  <- as.character(country_lkp[in_eu28_lum == TRUE]$nuts0_id)

fetch_cpsh1 <- function(crops, strucpro_code) {
  df <- eurostat::get_eurostat(
    id = "apro_cpsh1",
    filters = list(crops = crops, strucpro = strucpro_code, geo = eu28_codes),
    cache = FALSE
  )
  dt <- as.data.table(df)
  tcol <- intersect(c("TIME_PERIOD", "time"), names(dt))[1L]
  dt[, year_src := as.integer(substr(as.character(get(tcol)), 1L, 4L))]
  dt[, values := as.numeric(values)]
  dt[geo %in% eu28_codes & year_src >= 2000L & year_src <= 2022L,
     .(nuts0_id = as.character(geo), crops = as.character(crops), year_src, values)]
}

cat("  Fetching Eurostat apro_cpsh1 (G0000/G1000/G2000/G3000/G9100 AR_THS_HA & Q0000/ARA MAR_THS_HA)...\n")
ar_dt <- fetch_cpsh1(c("G0000", "G1000", "G2000", "G3000", "G9100"), "AR_THS_HA")
ma_dt <- fetch_cpsh1(c("Q0000", "ARA"), "MAR_THS_HA")

all_dt <- rbindlist(list(ar_dt, ma_dt), use.names = TRUE)
w_dt <- dcast(all_dt, nuts0_id + year_src ~ crops, value.var = "values", fun.aggregate = function(x) if (all(is.na(x))) NA_real_ else x[1L])
for (cc in c("G0000", "G1000", "G2000", "G3000", "G9100", "Q0000", "ARA")) {
  if (!cc %in% names(w_dt)) w_dt[, (cc) := NA_real_]
}

## Flag known early-2000s Eurostat G1000 == G2000 duplication (e.g., SE, FI, UK)
w_dt[, g_dup_flag := !is.na(G1000) & !is.na(G2000) & G1000 > 0 & abs(G1000 - G2000) < 1e-3]
## Reconstruct G0000 if missing but components exist
w_dt[is.na(G0000) & (!is.na(G1000) | !is.na(G2000) | !is.na(G3000) | !is.na(G9100)),
     G0000 := rowSums(.SD, na.rm = TRUE), .SDcols = c("G1000", "G2000", "G3000", "G9100")]

epoch_windows <- list(
  "2000" = 2000L:2002L,
  "2010" = 2008L:2012L,
  "2018" = 2016L:2020L
)

out_rows <- list()
for (ep in names(epoch_windows)) {
  yrs <- epoch_windows[[ep]]
  for (reg in eu28_codes) {
    sub_all <- w_dt[nuts0_id == reg]
    sub_win <- sub_all[year_src %in% yrs]

    ## Fodder (G0000): exclude g_dup_flag rows in 2000 window
    fod_win <- sub_win[!is.na(G0000) & G0000 > 0 & !(ep == "2000" & g_dup_flag)]
    fod_src <- paste0("window_", ep)
    if (nrow(fod_win) == 0L) {
      ## Fallback to nearest reliable year (preferring 2003-2012 for 2000)
      cand <- sub_all[!is.na(G0000) & G0000 > 0 & !g_dup_flag]
      if (nrow(cand) > 0L) {
        ep_int <- as.integer(ep)
        cand[, dist := abs(year_src - ep_int)]
        best_dist <- min(cand$dist)
        fod_win <- cand[dist == best_dist][1L]
        fod_src <- sprintf("nearest_reliable_%d", fod_win$year_src[1L])
      } else {
        fod_src <- "missing"
      }
    }
    fod_ha <- if (nrow(fod_win) > 0L) mean(fod_win$G0000, na.rm = TRUE) * 1000 else NA_real_
    n_fod  <- nrow(fod_win)

    ## Fallow (Q0000) & Arable (ARA)
    q_win <- sub_win[!is.na(Q0000) & Q0000 >= 0]
    if (nrow(q_win) == 0L) {
      cand_q <- sub_all[!is.na(Q0000) & Q0000 >= 0]
      if (nrow(cand_q) > 0L) {
        ep_int <- as.integer(ep)
        q_win <- cand_q[which.min(abs(year_src - ep_int))]
      }
    }
    q_ha <- if (nrow(q_win) > 0L) mean(q_win$Q0000, na.rm = TRUE) * 1000 else NA_real_

    ara_win <- sub_win[!is.na(ARA) & ARA > 0]
    if (nrow(ara_win) == 0L) {
      cand_a <- sub_all[!is.na(ARA) & ARA > 0]
      if (nrow(cand_a) > 0L) {
        ep_int <- as.integer(ep)
        ara_win <- cand_a[which.min(abs(year_src - ep_int))]
      }
    }
    ara_ha <- if (nrow(ara_win) > 0L) mean(ara_win$ARA, na.rm = TRUE) * 1000 else NA_real_

    out_rows[[length(out_rows) + 1L]] <- data.table(
      nuts0_id           = reg,
      year               = ep,
      eurostat_fodder_ha = fod_ha,
      eurostat_fallow_ha = q_ha,
      eurostat_ara_ha    = ara_ha,
      fodder_area_source = fod_src,
      n_years_used       = as.integer(n_fod)
    )
  }
}

fodder_tbl <- rbindlist(out_rows)[order(year, nuts0_id)]
assert_contract(
  fodder_tbl, "prep_eurostat_fodder/nat_fodder",
  req_cols = c("nuts0_id", "year", "eurostat_fodder_ha", "eurostat_fallow_ha", "eurostat_ara_ha", "fodder_area_source"),
  key_cols = c("nuts0_id", "year")
)

out_pq  <- file.path(SHARED_INPUT_DIR, "targets/pasture/eurostat_priors_nat_fodder.parquet")
out_csv <- file.path(SHARED_INPUT_DIR, "targets/pasture/eurostat_priors_nat_fodder.csv")
save_parquet_atomic(fodder_tbl, out_pq)
write_csv_atomic(fodder_tbl, out_csv)
write_output_sidecar(
  data_path = out_pq, product_name = "eurostat_priors_nat_fodder",
  run_id = "raw_ingest", domain = "pasture",
  spatial_meta = list(unit_id = "nuts0_id x year"),
  validation_summary = list(n_rows = nrow(fodder_tbl), source = "Eurostat apro_cpsh1 (G0000, Q0000, ARA)")
)
cat(sprintf("  [prep_eurostat_fodder] Saved %d rows to %s\n", nrow(fodder_tbl), out_pq))
print(fodder_tbl[year == "2018", .(nuts0_id, fod_kha = round(eurostat_fodder_ha/1000, 1), fallow_kha = round(eurostat_fallow_ha/1000, 1), ara_kha = round(eurostat_ara_ha/1000, 1), src = fodder_area_source)], nrows = 30)
cat("\n=== 2000 duplicated/fallback countries ===\n")
print(fodder_tbl[year == "2000" & fodder_area_source != "window_2000", .(nuts0_id, fod_kha = round(eurostat_fodder_ha/1000, 1), src = fodder_area_source)])
