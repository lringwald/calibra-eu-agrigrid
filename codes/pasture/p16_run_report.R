##### PASTURE p16: dynamic report objects, EU maps, Markdown + non-self-contained HTML run report
##### Renders non-self-contained HTML referencing relative fig/*.png via render_report_html().

library(dplyr)
library(tidyr)
library(data.table)
library(ggplot2)
library(patchwork)

if (!exists("PASTURE_RESULT_TAG")) {
  if (!file.exists("user_config.R")) stop("user_config.R not found.")
  source("user_config.R")
  source("codes/support/fun_contracts.R")
  source("codes/01_settings.R")
  source("codes/support/fun_pasture_contracts.R")
}
if (!exists("gwp_pair")) {
  pasture_constants <- load_pasture_constants(pasture_constants_csv)
  gwp_pair <- resolve_gwp(GWP_VERSION, pasture_constants)
}

out_base_p16 <- file.path(get_output_dir(), PASTURE_RESULT_TAG)
rep_dir <- file.path(out_base_p16, "report")
fig_dir <- file.path(rep_dir, "fig")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)

agg_path       <- file.path(out_base_p16, "aggregated", sprintf("%s_pasture_aggregated.rds", PASTURE_RESULT_TAG))
simu_path      <- file.path(out_base_p16, "simu_res", sprintf("%s_pasture_simu_res.rds", PASTURE_RESULT_TAG))
perf_path      <- file.path(rep_dir, "pasture_performance_summary.rds")
man_rds_path   <- file.path(out_base_p16, "pasture_run_manifest.rds")
man_json_path  <- file.path(out_base_p16, "pasture_run_manifest.json")

agg <- if (exists("agg_bundle", inherits = TRUE) && identical(agg_bundle$run_id, PASTURE_RESULT_TAG)) {
  agg_bundle
} else if (file.exists(agg_path)) {
  readRDS(agg_path)
} else {
  agg_dir_p <- file.path(out_base_p16, "aggregated")
  pq_cell  <- verify_parquet_suite(file.path(agg_dir_p, sprintf("%s_pasture_cell_all.parquet", PASTURE_RESULT_TAG)), PASTURE_RESULT_TAG, "pasture")
  pq_sp    <- verify_parquet_suite(file.path(agg_dir_p, sprintf("%s_pasture_species_summary.parquet", PASTURE_RESULT_TAG)), PASTURE_RESULT_TAG, "pasture")
  pq_ctry  <- verify_parquet_suite(file.path(agg_dir_p, sprintf("%s_pasture_country_summary.parquet", PASTURE_RESULT_TAG)), PASTURE_RESULT_TAG, "pasture")
  pq_n2g   <- verify_parquet_suite(file.path(agg_dir_p, sprintf("%s_pasture_nuts2_gamma.parquet", PASTURE_RESULT_TAG)), PASTURE_RESULT_TAG, "pasture")
  fb_pq    <- file.path(agg_dir_p, sprintf("%s_pasture_fallbacks.parquet", PASTURE_RESULT_TAG))
  ld_pq    <- file.path(agg_dir_p, sprintf("%s_pasture_ledger.parquet", PASTURE_RESULT_TAG))
  list(
    run_id          = PASTURE_RESULT_TAG,
    cell_all        = data.table::as.data.table(arrow::read_parquet(pq_cell)),
    species_all     = data.table::as.data.table(arrow::read_parquet(pq_sp)),
    country_all     = data.table::as.data.table(arrow::read_parquet(pq_ctry)),
    nuts2_gamma_all = data.table::as.data.table(arrow::read_parquet(pq_n2g)),
    ledger          = if (file.exists(ld_pq)) data.table::as.data.table(arrow::read_parquet(verify_parquet_suite(ld_pq, PASTURE_RESULT_TAG, "pasture"))) else data.table::data.table(),
    fallbacks       = if (file.exists(fb_pq)) data.table::as.data.table(arrow::read_parquet(verify_parquet_suite(fb_pq, PASTURE_RESULT_TAG, "pasture"))) else data.table::data.table()
  )
}
simu <- if (exists("simu_bundle", inherits = TRUE) && identical(simu_bundle$run_id, PASTURE_RESULT_TAG)) {
  simu_bundle
} else if (file.exists(simu_path)) {
  readRDS(simu_path)
} else {
  pq_simu_tot <- verify_parquet_suite(file.path(out_base_p16, "simu_res", sprintf("%s_pasture_simu_total.parquet", PASTURE_RESULT_TAG)), PASTURE_RESULT_TAG, "pasture")
  list(
    run_id     = PASTURE_RESULT_TAG,
    simu_total = data.table::as.data.table(arrow::read_parquet(pq_simu_tot))
  )
}
perf <- if (exists("perf_bundle", inherits = TRUE) && identical(perf_bundle$run_id, PASTURE_RESULT_TAG)) {
  perf_bundle
} else if (file.exists(perf_path)) {
  readRDS(perf_path)
} else {
  warning(sprintf("[p16] Performance bundle not found (%s); report performance tables will show placeholder.", perf_path))
  NULL
}
man <- if (exists("manifest", inherits = TRUE) && is.list(manifest) && identical(manifest$run_id, PASTURE_RESULT_TAG)) {
  manifest
} else if (file.exists(man_rds_path)) {
  readRDS(man_rds_path)
} else {
  jsonlite::fromJSON(man_json_path)
}

if (!identical(agg$run_id, PASTURE_RESULT_TAG) || !identical(simu$run_id, PASTURE_RESULT_TAG) || !identical(man$run_id, PASTURE_RESULT_TAG)) {
  stop("[p16] Suite/run_id mismatch between aggregated, SimU, and manifest files.")
}
if (!is.null(perf) && !identical(perf$run_id, PASTURE_RESULT_TAG)) {
  stop("[p16] Performance bundle run_id mismatch.")
}

fmt      <- fmt_num
pct      <- fmt_pct
md_table <- function(df, align = NULL) paste(knitr::kable(df, format = "pipe", align = align), collapse = "\n")

cell_all    <- data.table::as.data.table(agg$cell_all)
species_all <- as_tibble(agg$species_all)
country_all <- as_tibble(agg$country_all)
ledger_all  <- as_tibble(agg$ledger)
fallbacks   <- as_tibble(agg$fallbacks)
run_years   <- paste(sort(unique(country_all$year)), collapse = ", ")

write_csv_atomic(country_all, file.path(rep_dir, "country_summary.csv"))
write_csv_atomic(species_all, file.path(rep_dir, "species_targets_fulfilment.csv"))
write_csv_atomic(ledger_all,  file.path(rep_dir, "conservation_ledger.csv"))
write_csv_atomic(fallbacks,   file.path(rep_dir, "fallbacks_log.csv"))
if (!is.null(agg$nuts2_gamma_all) && nrow(agg$nuts2_gamma_all) > 0L) {
  write_csv_atomic(as_tibble(agg$nuts2_gamma_all), file.path(rep_dir, "nuts2_gamma_summary.csv"))
}
gamma_level_rep <- if ("gamma_level" %in% names(country_all) && any(!is.na(country_all$gamma_level))) {
  as.character(stats::na.omit(country_all$gamma_level)[1L])
} else if (exists("GAMMA_LEVEL", inherits = TRUE)) {
  tolower(as.character(GAMMA_LEVEL)[1L])
} else {
  "nuts0"
}

latest_year <- max(sort(unique(as.character(country_all$year))))
eu_totals_by_year <- country_all %>%
  group_by(year) %>%
  summarise(
    n_countries = n(),
    pasture_mha = sum(pasture_area_ha) / 1e6,
    forage_mt   = sum(forage_dm_t) / 1e6,
    lsu_m       = sum(lsu_total) / 1e6,
    ghg_lsk_mt  = sum(ghg_livestock_co2e_t) / 1e6,
    ghg_soil_mt = sum(ghg_pasture_soil_co2e_t) / 1e6,
    ghg_tot_mt  = sum(ghg_total_co2e_t) / 1e6,
    .groups     = "drop"
  ) %>%
  left_join(
    species_all %>%
      group_by(year) %>%
      summarise(
        milk_mt = sum(milk_t_alloc, na.rm = TRUE) / 1e6,
        meat_kt = sum(meat_t_alloc, na.rm = TRUE) / 1e3,
        .groups = "drop"
      ),
    by = "year"
  )
eu_totals <- eu_totals_by_year %>% filter(year == latest_year) %>% slice(1L)

max_ledger_err <- max(abs(ledger_all$rel_diff), na.rm = TRUE)

assert_prose(is.finite(max_ledger_err) && max_ledger_err <= 1e-4,
             "Pasture conservation ledger max relative deviation <= 1e-4", suite_id = PASTURE_RESULT_TAG)
assert_prose(eu_totals$pasture_mha > 0 && eu_totals$lsu_m > 0,
             "Positive EU pasture area and LSU allocated", suite_id = PASTURE_RESULT_TAG)

variant_id_rep_p <- Sys.getenv("VARIANT_ID", "main")
if (!nzchar(variant_id_rep_p)) variant_id_rep_p <- "main"

reg_p <- new_results_registry()
reg_p <- reg_add(reg_p, "n_countries", eu_totals$n_countries, "countries", 0L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "pasture_area_mha", eu_totals$pasture_mha, "Mha", 2L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "forage_dm_mt", eu_totals$forage_mt, "Mt DM", 2L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "lsu_m", eu_totals$lsu_m, "M LSU", 2L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "milk_mt", eu_totals$milk_mt, "Mt", 2L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "meat_kt", eu_totals$meat_kt, "kt", 0L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "ghg_livestock_mt_co2e", eu_totals$ghg_lsk_mt, "Mt CO2e/yr", 2L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "ghg_soil_mt_co2e", eu_totals$ghg_soil_mt, "Mt CO2e/yr", 2L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "ghg_total_mt_co2e", eu_totals$ghg_tot_mt, "Mt CO2e/yr", 2L, "eu_totals", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "max_ledger_rel_diff", max_ledger_err, "rel_diff", 2L, "ledger_all", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "n_fallbacks", nrow(fallbacks), "entries", 0L, "fallbacks", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "gamma_level", gamma_level_rep, "mode", 0L, "config", PASTURE_RESULT_TAG, variant_id_rep_p)
reg_p <- reg_add(reg_p, "gwp_version", GWP_VERSION, "metric", 0L, "config", PASTURE_RESULT_TAG, variant_id_rep_p)
write_results_registry(reg_p, file.path(rep_dir, "pasture_results_registry.csv"))

report_objects <- list(
  run_id              = PASTURE_RESULT_TAG,
  variant_id          = variant_id_rep_p,
  git_commit          = man$git_commit,
  git_branch          = man$git_branch,
  git_dirty           = man$git_dirty,
  engine_cascade_core = man$engine_cascade_core,
  created_utc         = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  eu_totals           = eu_totals,
  eu_totals_by_year   = eu_totals_by_year,
  max_ledger_err      = max_ledger_err,
  country_all         = country_all,
  species_all         = species_all,
  ledger_all          = ledger_all,
  fallbacks           = fallbacks,
  performance         = perf,
  simu_coverage       = simu$simu_total[, .(area_ha = sum(area_ha), lsu_total = sum(lsu_total)), by = .(nuts0_id, year)],
  results_registry    = reg_p
)
save_rds_atomic(report_objects, file.path(rep_dir, "pasture_report_objects.rds"))

## 1. 1 km EU Overview Map & Production/Soil Map (anchored to latest reference year if multi-year)
maps_ok <- requireNamespace("giscoR", quietly = TRUE) && requireNamespace("sf", quietly = TRUE)
eu_bg <- if (maps_ok) {
  tryCatch(giscoR::gisco_get_countries(region = "Europe"), error = function(e) {
    warning(sprintf("[p16] giscoR EU boundary lookup failed; omitting EU overview maps: %s", conditionMessage(e)))
    NULL
  })
} else {
  NULL
}
maps_ok <- !is.null(eu_bg)

if (maps_ok) {
  bg <- sf::st_transform(eu_bg, 3035)
  map_cell <- cell_all[as.character(year) == latest_year]
  km_res <- if (nrow(map_cell) > 25000L) 5L else 1L
  cell_area_km2 <- km_res * km_res
  grid_m <- km_res * 1000
  half_m <- grid_m / 2
  map_dt <- map_cell[, .(
    area_ha               = sum(area_ha),
    arable_fodder_area_ha = if ("arable_fodder_area_ha" %in% names(map_cell)) sum(arable_fodder_area_ha) else 0,
    forage_dm_t           = sum(forage_dm_t),
    lsu_total             = sum(lsu_total),
    milk_t                = sum(milk_t),
    meat_t                = sum(meat_t),
    co2_soc_t             = sum(co2_soc_t),
    ghg_total_co2e_t      = sum(ghg_total_co2e_t)
  ), by = .(
    x = floor(x_laea_m / grid_m) * grid_m + half_m,
    y = floor(y_laea_m / grid_m) * grid_m + half_m
  )]
  map_dt[, tot_forage_ha := area_ha + arable_fodder_area_ha]
  map_dt[, `:=`(
    pasture_pct = pmin(100, area_ha / cell_area_km2),
    yldf_ha     = fifelse(tot_forage_ha > 0, forage_dm_t / tot_forage_ha, NA_real_),
    lsu_ha      = fifelse(tot_forage_ha > 0, lsu_total / tot_forage_ha, NA_real_),
    ghg_co2e_ha = fifelse(tot_forage_ha > 0, ghg_total_co2e_t / tot_forage_ha, NA_real_),
    soc_co2_ha  = fifelse(area_ha > 0, co2_soc_t / area_ha, NA_real_),
    milk_km2    = milk_t / cell_area_km2,
    meat_km2    = meat_t / cell_area_km2
  )]

  xr   <- range(map_dt$x); yr <- range(map_dt$y)
  xlim <- c(xr[1] - 1.5e5, xr[2] + 1.5e5)
  ylim <- c(yr[1] - 1.5e5, yr[2] + 1.5e5)

  ov_panel <- function(fill_aes, scale, title) {
    ggplot() +
      geom_sf(data = bg, fill = IBIOM_PALETTE$land_bg, colour = NA) +
      geom_raster(data = map_dt, aes(x = x, y = y, fill = {{ fill_aes }})) +
      geom_sf(data = bg, fill = NA, colour = IBIOM_PALETTE$border, linewidth = 0.2) +
      scale +
      coord_sf(crs = 3035, xlim = xlim, ylim = ylim, expand = FALSE, datum = NA) +
      labs(title = title, x = NULL, y = NULL) +
      theme_ibiom_map(10)
  }

  cap99   <- function(v) signif(quantile(v[is.finite(v)], 0.99, na.rm = TRUE), 2)
  lsu_cap <- cap99(map_dt$lsu_ha)
  ghg_cap <- cap99(abs(map_dt$ghg_co2e_ha))
  mk_cap  <- cap99(map_dt$milk_km2)
  mt_cap  <- cap99(map_dt$meat_km2)
  soc_cap <- cap99(abs(map_dt$soc_co2_ha))

  p1 <- ov_panel(pasture_pct,
                 scale_fill_distiller(palette = "YlGn", direction = 1, limits = c(0, 100), name = "% of cell"),
                 sprintf("Pasture & grassland share (LUM %s)", fmt_lum_set(lum_grass_map)))
  p2 <- ov_panel(pmin(yldf_ha, cap99(map_dt$yldf_ha)),
                 scale_fill_viridis_c(option = "viridis", name = "t DM/ha"),
                 "EPIC forage yield (yldf_t_dm_ha)")
  p3 <- ov_panel(pmin(lsu_ha, lsu_cap),
                 scale_fill_viridis_c(option = "rocket", direction = -1, limits = c(0, lsu_cap), name = "LSU/ha"),
                 sprintf("Sustained stocking density (capped at %s)", lsu_cap))
  p4 <- ov_panel(pmax(pmin(ghg_co2e_ha, ghg_cap), -ghg_cap),
                 scale_fill_ibiom_div(limits = c(-ghg_cap, ghg_cap), name = "t CO2e/ha"),
                 sprintf("Net livestock + pasture GHG (%s)", GWP_VERSION))

  fig00 <- (p1 | p2) / (p3 | p4) +
    plot_annotation(
      title = sprintf("Downscaled Pasture & Livestock Overview (%s, 1 km, run %s)", latest_year, PASTURE_RESULT_TAG),
      caption = sprintf("Working draft | Commit %s | Spatial carrying-capacity proxy gamma_c = EPIC Forage / FAOSTAT LSU", substr(man$git_commit, 1, 7)),
      theme = theme(plot.title = element_text(face = "bold", size = 13))
    )
  ggsave_atomic(file.path(fig_dir, "00_eu_pasture_overview.png"), fig00, width = 12, height = 9.5, dpi = 220, bg = "white")

  p5 <- ov_panel(pmin(milk_km2, mk_cap),
                 scale_fill_distiller(palette = "Blues", direction = 1, limits = c(0, mk_cap), name = "t/km^2"),
                 sprintf("Milk production (capped at %s)", mk_cap))
  p6 <- ov_panel(pmin(meat_km2, mt_cap),
                 scale_fill_distiller(palette = "OrRd", direction = 1, limits = c(0, mt_cap), name = "t/km^2"),
                 sprintf("Ruminant meat production (capped at %s)", mt_cap))
  p7 <- ov_panel(pmax(pmin(soc_co2_ha, soc_cap), -soc_cap),
                 scale_fill_ibiom_div(limits = c(-soc_cap, soc_cap), name = "t CO2/ha"),
                 "Pasture SOC CO2 flux (- = uptake)")
  fig01 <- (p5 | p6 | p7) +
    plot_annotation(
      title = sprintf("Milk, Meat & Pasture Soil Carbon Flux (%s, 1 km, run %s)", latest_year, PASTURE_RESULT_TAG),
      theme = theme(plot.title = element_text(face = "bold", size = 13))
    )
  ggsave_atomic(file.path(fig_dir, "01_eu_production_and_soil.png"), fig01, width = 16, height = 5.4, dpi = 220, bg = "white")
}

perf_plot_src <- file.path(out_base_p16, "plot", "pasture_independent_performance.png")
if (file.exists(perf_plot_src)) {
  copy_file_atomic(perf_plot_src, file.path(fig_dir, "02_independent_performance_checks.png"))
}

multi_yr_p <- n_distinct(country_all$year) > 1L

coef_plot_src <- file.path(out_base_p16, "plot", "grazing_feed_coef_and_mfa.png")
if (file.exists(coef_plot_src)) {
  copy_file_atomic(coef_plot_src, file.path(fig_dir, "03_grazing_feed_coefficient_comparison.png"))
} else {
  lum_rng_p16 <- if (exists("lum_grass_map", inherits = TRUE) && length(lum_grass_map) > 0L) fmt_lum_set(lum_grass_map) else "15-25"
  lbl_tot_p16 <- sprintf("Total gamma_c (LUM %s / LSU)", lum_rng_p16)
  coef_df <- country_all %>%
    select(
      nuts0_id, year,
      !!lbl_tot_p16                       := grazing_feed_coef_t_dm_lsu,
      `Direct Pasture gamma_c (grazed)`    = direct_grazing_coef_t_lsu,
      `Eurostat MF1222 / LSU`              = mfa_grazed_per_lsu
    ) %>%
    pivot_longer(-c(nuts0_id, year), names_to = "Benchmark", values_to = "t_dm_lsu")
  fig03 <- ggplot(coef_df, aes(x = nuts0_id, y = t_dm_lsu, fill = Benchmark)) +
    geom_col(position = position_dodge(width = 0.65), width = 0.55) +
    labs(title = sprintf("Endogenous grazing feed coefficient vs Eurostat EW-MFA MF1222 (%s)", run_years),
         subtitle = "National spatial carrying-capacity proxy (LSU a pixel can sustain), not a comprehensive physiological feed parameter",
         x = "Country", y = "t DM / LSU / yr", fill = NULL) +
    theme_ibiom()
  if (multi_yr_p) fig03 <- fig03 + facet_wrap(~ year, scales = "free_y")
  ggsave_atomic(file.path(fig_dir, "03_grazing_feed_coefficient_comparison.png"), fig03, width = 9.5, height = 5, dpi = 220, bg = "white")
}

ghg_raw <- cell_all[, .(
  ch4_ent = sum(ch4_enteric_t),
  ch4_mms = sum(ch4_manure_mgt_t),
  n2o_mms = sum(n2o_manure_mgt_total_t),
  n2o_prp = sum(n2o_pasture_prp_total_t),
  n2o_app = sum(n2o_manure_applied_total_t),
  n2o_syn = sum(n2o_synth_fert_total_t),
  co2_soc = sum(co2_soc_t)
), by = .(nuts0_id, year)]
ghg_wide <- ghg_raw[, .(
  nuts0_id           = nuts0_id,
  year               = year,
  `Enteric CH4`      = ch4_ent * gwp_pair[["ch4"]] / 1e6,
  `Manure Mgt CH4`   = ch4_mms * gwp_pair[["ch4"]] / 1e6,
  `Manure Mgt N2O`   = n2o_mms * gwp_pair[["n2o"]] / 1e6,
  `Pasture PRP N2O`  = n2o_prp * gwp_pair[["n2o"]] / 1e6,
  `Manure Appl N2O`  = n2o_app * gwp_pair[["n2o"]] / 1e6,
  `Synth N Fert N2O` = n2o_syn * gwp_pair[["n2o"]] / 1e6,
  `Pasture SOC CO2`  = co2_soc / 1e6
)]
ghg_stack <- data.table::melt(
  ghg_wide,
  id.vars         = c("nuts0_id", "year"),
  variable.name   = "Source",
  value.name      = "Mt_CO2e",
  variable.factor = FALSE
)
rm(ghg_raw, ghg_wide)

fig04_left <- ggplot(ghg_stack, aes(x = nuts0_id, y = Mt_CO2e, fill = Source)) +
  geom_col() +
  geom_hline(yintercept = 0, colour = "black", linewidth = 0.3) +
  labs(title = sprintf("Full GHG budget by pathway (Mt CO2e, %s)", GWP_VERSION), x = "Country", y = "Mt CO2e/yr") +
  scale_fill_manual(values = IBIOM_PALETTE$cat) +
  theme_ibiom()
if (multi_yr_p) fig04_left <- fig04_left + facet_wrap(~ year, scales = "free_y")

unf_comp <- species_all %>%
  group_by(nuts0_id, year) %>%
  summarise(
    `FAO TIER 1` = sum(ch4_enteric_fao_t + ch4_manure_mgt_fao_t, na.rm = TRUE) / 1e3,
    `UNFCCC`     = if (all(is.na(ch4_enteric_unfccc_t) & is.na(ch4_manure_mgt_unfccc_t))) NA_real_ else sum(ch4_enteric_unfccc_t + ch4_manure_mgt_unfccc_t, na.rm = TRUE) / 1e3,
    .groups = "drop"
  ) %>%
  pivot_longer(-c(nuts0_id, year), names_to = "Inventory", values_to = "kt_CH4")

fig04_right <- ggplot(unf_comp, aes(x = nuts0_id, y = kt_CH4, fill = Inventory)) +
  geom_col(position = position_dodge(width = 0.65), width = 0.55) +
  labs(title = "CH4 (Enteric + Manure Mgt): FAO TIER 1 vs UNFCCC", x = "Country", y = "kt CH4/yr", fill = NULL) +
  scale_fill_manual(values = IBIOM_PALETTE$cat[1:2]) +
  theme_ibiom()
if (multi_yr_p) fig04_right <- fig04_right + facet_wrap(~ year, scales = "free_y")

fig04 <- fig04_left | fig04_right
ggsave_atomic(file.path(fig_dir, "04_ghg_breakdown_and_sources.png"), fig04, width = 13, height = 5.5, dpi = 220, bg = "white")

ctry_md <- country_all %>% transmute(
  Country             = nuts0_id,
  Year                = year,
  `Area (km2)`        = fmt(pasture_area_ha / 100),
  `Mean YLDF (t/ha)`  = fmt(mean_yldf_t_dm_ha, 2),
  `Forage (Mt DM)`    = fmt(forage_dm_t / 1e6, 2),
  `LSU (M)`           = fmt(lsu_total / 1e6, 3),
  `gamma_c (tot)`     = fmt(grazing_feed_coef_t_dm_lsu, 2),
  `gamma_c (direct)`  = fmt(direct_grazing_coef_t_lsu, 2),
  `MF1222/LSU`        = ifelse(is.na(mfa_grazed_per_lsu), "n/a", fmt(mfa_grazed_per_lsu, 2)),
  `Net GHG (Mt CO2e)` = fmt(ghg_total_co2e_t / 1e6, 2),
  `KL prior div`      = ifelse(is.na(prior_kl_div), "n/a", fmt(prior_kl_div, 3)),
  `COG vs tbl err`    = ifelse(is.na(raster_table_max_rel_diff), "n/a", sprintf("%.1e", raster_table_max_rel_diff))
)

perf_lsk_md <- if (!is.null(perf)) {
  as_tibble(perf$lsk_by_species) %>% transmute(
    Species                        = species,
    `NUTS2`                        = n_nuts2,
    `R2 (IPF)`                     = fmt(r2_heads_ipf, 3),
    `R2 (Forage base)`             = fmt(r2_heads_base_forage, 3),
    `R2 (Area base)`               = fmt(r2_heads_base_area, 3),
    `RMSE k (IPF / Base)`          = paste0(fmt(rmse_k_ipf, 1), " / ", fmt(rmse_k_base_forage, 1)),
    `Alloc Disagr pp (IPF / Base)` = paste0(fmt(mean_alloc_disagr_pp_ipf, 1), " / ", fmt(mean_alloc_disagr_pp_forage, 1))
  )
} else data.frame(Note = "Run p13b_performance_checks.R first.")

perf_cap_md <- if (!is.null(perf)) {
  merge(
    as_tibble(perf$nuts2_total_lsu),
    as_tibble(perf$nuts2_milk)[, c("nuts0_id", "year", "r2", "rmse_kt", "alloc_disagr_pp", "r2_base_forage")],
    by = c("nuts0_id", "year"), all.x = TRUE
  ) %>% transmute(
    Country            = nuts0_id,
    `NUTS2`            = n_nuts2,
    `Biophys LSU R2`   = fmt(r2_lsu, 3),
    `Biophys Spearman` = fmt(spearman_rho_lsu, 3),
    `Soft Comp Agree`  = fmt(mean_soft_comp_agree, 3),
    `Milk R2 (Mod/Base)` = paste0(fmt(r2, 3), " / ", fmt(r2_base_forage, 3)),
    `Milk RMSE (kt)`   = fmt(rmse_kt, 1),
    `Milk Disagr (pp)` = fmt(alloc_disagr_pp, 1)
  )
} else data.frame(Note = "Run p13b_performance_checks.R first.")

perf_simu_unf_md <- if (!is.null(perf)) {
  merge(as_tibble(perf$simu_benchmark), as_tibble(perf$unfccc_by_country), by = c("nuts0_id", "year"), all.x = TRUE) %>%
    transmute(
      Country                  = nuts0_id,
      `simu_ids`               = fmt(n_simuid),
      `Area R2 vs EPIC X15-25` = fmt(r2_area_vs_epic_mgt, 3),
      `Area MAE (ha)`          = fmt(mae_area_ha, 1),
      `Forage R2 vs REF`       = fmt(r2_forage_vs_epic_ref, 3),
      `Tier1 vs UNFCCC ent CH4` = sprintf("%+.1f%%", ent_rel_diff_pct),
      `Tier1 vs UNFCCC man CH4` = sprintf("%+.1f%%", man_rel_diff_pct),
      `Species r (UNFCCC)`     = fmt(r_sp_ch4_ent, 3)
    )
} else data.frame(Note = "Run p13b_performance_checks.R first.")

sp_md <- species_all %>% transmute(
  Country        = nuts0_id,
  Year           = year,
  Species        = species,
  `Heads (k)`    = fmt(heads_alloc / 1e3, 1),
  `LSU (k)`      = fmt(lsu_alloc / 1e3, 1),
  `Milk (kt)`    = fmt(milk_t_alloc / 1e3, 1),
  `Meat (kt)`    = fmt(meat_t_alloc / 1e3, 1),
  `CH4 ent (kt)` = fmt(ch4_enteric_t / 1e3, 2),
  `Lsk GHG (Mt)` = fmt(ghg_livestock_co2e_t / 1e6, 2)
)

fb_md <- if (nrow(fallbacks) > 0L) {
  fallbacks %>% transmute(
    Stage = stage, Country = nuts0_id, Year = year, Kind = kind,
    Used = used, Affected = ifelse(is.na(affected_share), "-", paste0(fmt(100 * affected_share, 2), "%"))
  )
} else data.frame(Note = "No fallbacks triggered.")

map_md <- function(name, alt) if (file.exists(file.path(fig_dir, name))) c(sprintf("![%s](fig/%s)", alt, name), "") else NULL

L <- c(
  sprintf("# Pasture & Ruminant Livestock Disaggregation — Run Report `%s`", PASTURE_RESULT_TAG),
  "",
  format_tier_banner(suite_id = PASTURE_RESULT_TAG, bundle_name = "pasture_report_objects.rds", git_commit = man$git_commit),
  "",
  sprintf("**Year(s):** %s &nbsp;|&nbsp; **Countries:** %d &nbsp;|&nbsp; **Gamma level:** `%s` &nbsp;|&nbsp; **GWP:** %s (`CH4=%g`, `N2O=%g`) &nbsp;|&nbsp; **Report created:** %s",
          run_years, eu_totals$n_countries, gamma_level_rep, GWP_VERSION, gwp_pair[["ch4"]], gwp_pair[["n2o"]], format(Sys.Date())),
  "",
  sprintf("**Code:** branch `%s`, commit `%s`%s",
          man$git_branch, substr(man$git_commit, 1, 7),
          if (isTRUE(man$git_dirty)) " (**uncommitted working-tree changes present during run**)" else ""),
  "",
  sprintf("## 1. Summary%s", if (multi_yr_p) sprintf(" (Latest Year: %s)", latest_year) else ""),
  "",
  sprintf("* **Total pasture area (LUM %s):** %s Mha producing %s Mt DM of EPIC forage biomass.",
          fmt_lum_set(lum_grass_map), fmt(eu_totals$pasture_mha, 2), fmt(eu_totals$forage_mt, 2)),
  sprintf("* **Livestock & production reconciled 100%% to FAOSTAT:** %s M LSU, %s Mt raw milk, %s kt carcass meat.",
          fmt(eu_totals$lsu_m, 2), fmt(eu_totals$milk_mt, 2), fmt(eu_totals$meat_kt, 0)),
  sprintf("* **Full GHG budget (%s):** %s Mt CO2e/yr net (%s Mt CO2e livestock; %s Mt CO2e pasture soils).",
          GWP_VERSION, fmt(eu_totals$ghg_tot_mt, 2), fmt(eu_totals$ghg_lsk_mt, 2), fmt(eu_totals$ghg_soil_mt, 2)),
  sprintf("* **Conservation ledger:** max relative deviation across all stages and checks = `%.2e`.", max_ledger_err),
  "",
  map_md("00_eu_pasture_overview.png", "Pasture & Livestock 1 km Overview"),
  map_md("01_eu_production_and_soil.png", "Milk, Meat & Soil C Flux"),
  "## 2. Country Summary & Endogenous Grazing Feed Coefficient",
  "",
  if (identical(gamma_level_rep, "nuts2")) {
    paste0(
      "> **Methodological note (`GAMMA_LEVEL = \"nuts2\"`, Part A spatial proxy):** Regional ",
      "`gamma_r = B_r / LSU_r` is calibrated per `NUTS2` from Eurostat FSS (`ef_lsk_*`) harmonized ",
      "to `FAOSTAT_EK` LSU, clamped to `[0.25, 4.0] x gamma_c` (regions with `< 0.01%` forage share or ",
      "absent from FSS fall back to national `gamma_c`), and renormalized to preserve exact national ",
      "FAOSTAT LSU totals (audit table: `nuts2_gamma_summary.csv`). This remains a **spatial ",
      "carrying-capacity proxy** restricted to grassland classes (`LUM ", fmt_lum_set(lum_grass_map), "`) rather than ",
      "a full physiological feed balance — arable-ley/silage-dominated systems with tiny permanent-pasture ",
      "footprints (notably Finland) therefore exhibit very low `gamma` and elevated per-ha stocking rates ",
      "(Part B remains shelved in `docs/future_dev_subnational_feed_balance.md`)."
    )
  } else {
    paste0(
      "> **Methodological note (`gamma_c` spatial proxy):** `grazing_feed_coef_t_dm_lsu` ",
      "(`gamma_c = sum(forage_dm_t) / LSU_c`) acts strictly as a **national spatial carrying-capacity proxy** ",
      "estimating how many ruminant LSU a forage pixel (`LUM ", fmt_lum_set(lum_grass_map), "`) can sustain proportionally to forage DM ",
      "(`lsu_total = forage_dm_t / gamma_c`), **not** a comprehensive physiological ",
      "feed-requirement parameter. ",
      if (isTRUE(exists("INCLUDE_ARABLE_FODDER", inherits = TRUE) && isTRUE(INCLUDE_ARABLE_FODDER))) {
        paste0(
          "In this run (`INCLUDE_ARABLE_FODDER = TRUE`), arable green fodder (`LUM 99`, constrained by Eurostat `apro_cpsh1` `G0000` ",
          "and `MF1221` DM) is explicitly represented spatially alongside permanent/heterogeneous grassland (`arable_fodder_area_ha` ",
          "exported separately from LUM grassland `area_ha`), while concentrates and imported feed remain absorbed nationally via `gamma_c`."
        )
      } else {
        paste0(
          "Non-pasture feed (maize silage, arable temporary leys/green fodder, concentrates, and ",
          "imported feed) is implicitly absorbed nationally rather than balanced regionally — arable-ley systems with tiny ",
          "permanent-pasture footprints (notably Finland) therefore exhibit very low `gamma_c` and elevated per-ha stocking rates ",
          "(Part A optional `GAMMA_LEVEL = \"nuts2\"` and shelved Part B are documented in ",
          "`docs/future_dev_subnational_feed_balance.md`)."
        )
      }
    )
  },
  "",
  md_table(ctry_md, align = c("l", "l", rep("r", ncol(ctry_md) - 2))),
  "",
  "### 2.1 Grassland LUM Class & EPIC Parameter Mapping Breakdown",
  "",
  {
    lum_pq_p16 <- file.path(out_base_p16, "aggregated", sprintf("%s_pasture_lum_all.parquet", PASTURE_RESULT_TAG))
    lum_dt_p16 <- if (!is.null(agg$lum_all)) {
      data.table::as.data.table(agg$lum_all)
    } else if (file.exists(lum_pq_p16)) {
      data.table::as.data.table(arrow::read_parquet(lum_pq_p16))
    } else NULL
    if (!is.null(lum_dt_p16) && nrow(lum_dt_p16) > 0L) {
      leg_p16 <- load_lookup_csv(lum_grass_classes_csv, req_cols = c("lum_class", "system_label", "grazing_mode", "allow_synth_nfert"), key_cols = "lum_class")
      lum_yr_p16 <- lum_dt_p16[as.character(year) == latest_year, .(
        area_ha     = sum(area_ha, na.rm = TRUE),
        forage_dm_t = sum(forage_dm_t, na.rm = TRUE)
      ), by = lum_class][order(lum_class)]
      lum_yr_p16 <- merge(lum_yr_p16, leg_p16[, .(lum_class = as.integer(lum_class), system_label, grazing_mode, allow_synth_nfert)], by = "lum_class", all.x = TRUE)
      tot_a_l16  <- sum(lum_yr_p16$area_ha, na.rm = TRUE)
      tot_dm_l16 <- sum(lum_yr_p16$forage_dm_t, na.rm = TRUE)
      lum_yr_p16[, epic_map := data.table::fifelse(
        lum_class == 4012L, "Proxy: EPIC LUM 17 (Tier 3 Mod)",
        data.table::fifelse(
          lum_class == 4013L, "Proxy: EPIC LUM 18 (Tier 4 Ext, N=0)",
          data.table::fifelse(lum_class == 99L, "Cropland OthAgr + Mown + MF1221", "Native EPIC")
        )
      )]
      lum_md_tbl <- lum_yr_p16 %>% transmute(
        LUM              = lum_class,
        System           = system_label,
        `Grazing Mode`   = grazing_mode,
        `Synth N`        = ifelse(isTRUE(allow_synth_nfert) | allow_synth_nfert == TRUE, "Yes", "No"),
        `EPIC Mapping`   = epic_map,
        `Area (ha)`      = fmt(area_ha, 0),
        `Area (%)`       = fmt(100 * area_ha / max(tot_a_l16, 1e-9), 2),
        `Forage (kt DM)` = fmt(forage_dm_t / 1e3, 1),
        `DM (%)`         = fmt(100 * forage_dm_t / max(tot_dm_l16, 1e-9), 2),
        `Mean YLDF`      = fmt(forage_dm_t / pmax(area_ha, 1e-9), 2)
      )
      md_table(lum_md_tbl, align = c("r", "l", "l", "c", "l", rep("r", 5)))
    } else {
      "*LUM-class breakdown table unavailable (`pasture_lum_all.parquet` not found).*"
    }
  },
  "",
  "![Grazing feed coefficient vs MF1222](fig/03_grazing_feed_coefficient_comparison.png)",
  "",
  "## 3. Non-Self-Contained Performance Evaluation",
  "",
  map_md("02_independent_performance_checks.png", "Independent External & Sub-National Performance Benchmarks"),
  if (identical(gamma_level_rep, "nuts2")) {
    "> *Note (`GAMMA_LEVEL = \"nuts2\"`): Eurostat FSS (`ef_lsk_*`) NUTS2 totals inform regional `gamma_r` row margins, so Section 3.1/3.2 NUTS2 LSU agreement reflects calibrated alignment rather than out-of-sample validation; `agr_r_milkpr`, `simu_id` EPIC benchmarks, and UNFCCC remain independent.*"
  } else {
    NULL
  },
  if (identical(gamma_level_rep, "nuts2")) "" else NULL,
  "### 3.1 Sub-National NUTS2 Livestock Allocation vs. Eurostat FSS (`ef_lsk_*`) & Baselines",
  "",
  md_table(perf_lsk_md, align = c("l", rep("r", ncol(perf_lsk_md) - 1))),
  "",
  "### 3.2 Pure Biophysical Carrying Capacity (`LUM x EPIC Forage`) & Regional Milk (`agr_r_milkpr`)",
  "",
  md_table(perf_cap_md, align = c("l", rep("r", ncol(perf_cap_md) - 1))),
  "",
  "### 3.3 Multi-Resolution `simu_id` EPIC Benchmark & UNFCCC GHG Inventory Comparison",
  "",
  md_table(perf_simu_unf_md, align = c("l", rep("r", ncol(perf_simu_unf_md) - 1))),
  "",
  "### 3.4 Species Allocation Summary",
  "",
  md_table(sp_md, align = c("l", "l", "l", rep("r", ncol(sp_md) - 3))),
  "",
  "## 4. Full GHG Emissions Breakdown",
  "",
  "![GHG breakdown and source comparison](fig/04_ghg_breakdown_and_sources.png)",
  "",
  "## 5. Technical Appendix (Generated from Manifest)",
  "",
  "### 5.1 Fallbacks & Imputations Logged",
  "",
  md_table(fb_md),
  "",
  if (!is.null(man$input_files) && length(man$input_files) > 0L) {
    in_f_p <- unlist(man$input_files)
    in_m_p <- if (!is.null(man$input_md5)) unlist(man$input_md5) else rep(NA_character_, length(in_f_p))
    if (length(in_m_p) != length(in_f_p)) in_m_p <- rep(NA_character_, length(in_f_p))
    in_df_p <- data.frame(Input = basename(in_f_p), MD5 = in_m_p, stringsAsFactors = FALSE)
    c("### 5.2 Input Datasets & Checksums", "", md_table(in_df_p), "")
  } else NULL,
  "### 5.3 Resolved Configuration, Solver & Software Stack",
  "",
  sprintf("* **Suite ID:** `%s` | **Variant ID:** `%s` | **Results registry:** `pasture_results_registry.csv` (%d keys)", PASTURE_RESULT_TAG, variant_id_rep_p, nrow(reg_p)),
  sprintf("* `INPUT_DIR = \"%s\"`, `LIVESTOCK_ACCOUNTING_SOURCE = \"%s\"`, `FAOSTAT_EMISSION_SOURCE = \"%s\"`, `USE_EUROSTAT_PRIORS = %s`, `GAMMA_LEVEL = \"%s\"`, `INCLUDE_ARABLE_FODDER = %s`, `GWP_VERSION = \"%s\"`, `lum_grass_map = %s`",
          INPUT_DIR, LIVESTOCK_ACCOUNTING_SOURCE, FAOSTAT_EMISSION_SOURCE, USE_EUROSTAT_PRIORS, gamma_level_rep,
          isTRUE(exists("INCLUDE_ARABLE_FODDER", inherits = TRUE) && isTRUE(INCLUDE_ARABLE_FODDER)),
          GWP_VERSION, fmt_lum_set(lum_grass_map)),
  {
    soft_p <- ext_soft_versions()
    sprintf("* `%s`, `terra %s`, `sf %s`, `data.table %s`, `eurostat %s`, `arrow %s`, `GDAL %s`, `PROJ %s`, `GEOS %s`",
            R.version.string, as.character(packageVersion("terra")), as.character(packageVersion("sf")),
            as.character(packageVersion("data.table")), as.character(packageVersion("eurostat")), as.character(packageVersion("arrow")),
            soft_p$gdal %||% "n/a", soft_p$proj %||% "n/a", soft_p$geos %||% "n/a")
  },
  {
    eng <- man$engine_cascade_core
    if (is.list(eng) && length(eng) > 0L) {
      sprintf("* **IPF solver:** `cascadecore::fienberg` v%s (%s: `%s`, commit `%s`%s)",
              eng$version, eng$source, eng$path,
              if (is.null(eng$commit) || is.na(eng$commit)) "vendored" else substr(eng$commit, 1L, 7L),
              if (isTRUE(eng$dirty)) ", uncommitted changes" else "")
    } else {
      "* **IPF solver:** `cascadecore::fienberg`"
    }
  },
  ""
)

md_file <- file.path(rep_dir, sprintf("%s_pasture_run_report.md", PASTURE_RESULT_TAG))
res_rep <- render_report_html(
  md_lines       = L,
  md_path        = md_file,
  title          = sprintf("Pasture Run Report %s", PASTURE_RESULT_TAG),
  self_contained = FALSE
)
message("  [p16] Run report written to ", res_rep$md_path, " (+ ", basename(res_rep$html_path), ")")
