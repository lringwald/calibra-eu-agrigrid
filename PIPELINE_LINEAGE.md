# Pipeline Lineage (`PIPELINE_LINEAGE.md`)

Provenance and control-flow lineage for `calibra-eu-agrigrid` (`CALIBRA-EU-AgriGrid`, unified Cropland, Pasture-Livestock & Agricultural GHG downscaling repository). See [`docs/rename_manifest.csv`](docs/rename_manifest.csv) for all harmonized identifiers and [`SOURCES.md`](SOURCES.md) for raw dataset provenance.

---

## 1. Shared Control-Flow DAG

```text
  codes/support/fun_contracts.R     Atomic I/O, hydration checks, COG (FLT4S, NA=-9999), Parquet, 9-group JSON
         │                          sidecars, boundary adapters, non-self-contained HTML rendering, cascade-core loader
         ▼
  codes/support/fun_reporting.R     Document Tier banners, Results Registry, prose assertions, verify_parquet_suite(),
         │                          shared house-style themes/palettes (IBIOM_PALETTE, theme_ibiom, theme_ibiom_map)
         ▼
  codes/support/fun_agri_ghg.R      IPCC 2019 Tier 1 synthetic N2O + mineral SOC CO2 accounting (Cropland + Unified)
         ▼
  codes/01_settings.R               Multi-root path resolution, 12 dictionaries (codes/support/dictionaries/*.csv)
         │
         ├──▶ [Cropland: main.R]
         │      02_prepare_inputs.R -> 03_load_shared_inputs.R -> per (nuts0_id x year):
         │      04 (init) -> 05 (LUM startmap) -> 06 (Storm priors) -> 07 (EPIC/GLOBIOM + crosswalk)
         │      -> 08 (targets) -> 09 (cascadecore::downscale + KL) -> 10 (Bonn irri)
         │      -> 11 (yield shifter + fun_agri_ghg) -> 12 (FLT4S COG + GPKG + Parquet + COG-vs-table <= 1e-4)
         │      -> 13 (explicit aggregation + 4 Parquets incl. country_diag) -> 14 (plots)
         │      -> 15 (SimU incl. GHG + GLOBIOM LU) -> cropland_run_manifest.{rds,json}
         │      -> 16 (Results Registry + cropland_conservation_ledger.csv + Technical Appendix + HTML report)
         │
         ├──▶ [Pasture & Livestock: main_pasture.R]
         │      p00_check_env.R -> p02_prepare_pasture_inputs.R -> p03_load_shared_pasture.R -> per (nuts0_id x year):
         │      p04 (init + curr_lum_source) -> p05 (LUM 15..25) -> p07 (EPIC Grass)
         │      -> p09 (gamma_c/r + cascadecore::fienberg + KL + density/year_gap flags) -> p10 (milk/meat)
         │      -> p11 (GLE/EMN livestock + land CO2_SOC / N2O) -> p12 (24-band COG + GPKG + Parquet)
         │      -> p13 (explicit aggregation + 7 Parquets) -> p15 (SimU agg) -> p13b (5 external benchmarks)
         │      -> p14 (plots) -> pasture_run_manifest.{rds,json}
         │      -> p16 (Results Registry + Technical Appendix + non-self-contained HTML report)
         │
         └──▶ [Unified Agricultural GHG: codes/17_unified_agri_emissions.R]
                Joins cropland_alloc + pasture_cell_all -> GWP consistency + signed-magnitude conservation checks
                -> agri_ghg_unified_1km.parquet + agri_ghg_unified_by_country.csv + 5 COGs + unified_agri_emissions_manifest.json
```

---

## 2. Pre-Refactor Baseline Reference (`52b4e23`, Pasture Trial `AT/NL/ES 2018`, Hosted `ibiom_LUM_europe_100m_2018.tif`)

Recorded pre-harmonization baseline totals (`output/pasture_v1/report/country_summary.csv` at commit `52b4e23`, used to verify strict numerical & CRS invariance across the `snake_case` refactor):

| `nuts0_id` | `year` | `pasture_area_ha` | `forage_dm_t` | `lsu_total` | `ghg_livestock_co2e_t` | `ghg_pasture_soil_co2e_t` | `ghg_total_co2e_t` |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `AT` | `2018` | `969,673` | `2,898,335.88` | `1,771,317.0` | `5,533,154.1` | `-780,746.07` | `4,752,408.03` |
| `ES` | `2018` | `5,577,821` | `9,756,998.23` | `7,721,263.0` | `22,085,232.9` | `-3,970,706.40` | `18,114,526.50` |
| `NL` | `2018` | `730,948` | `4,875,803.44` | `3,447,100.0` | `12,014,912.7` | `-795,162.55` | `11,219,750.15` |

---

## 3. Canonical Artifact Registry (`codes/support/dictionaries/`)

* `country_nuts0_lookup.csv` (`32` countries, `in_eu28_lum`)
* `crop_lookup.csv` (`20` canonical crop codes + `OthAgr`)
* `crop_crosswalk_epic.csv` (`9` EPIC proxy mappings)
* `aquastat_crop_crosswalk.csv` (`38` direct + aggregate AQUASTAT items)
* `lum_crop_classes.csv` (`M1.rf`..`M5.rf`, `M5.ir`, `OthAgr` incl. `M3.rf -> HI`)
* `storm_prior_bands.csv` (`26` CAPRI prior band indices)
* `cropland_layer_catalogue.csv` (`13` cropland raster layers incl. GHG variables, `FLT4S`, `NAflag = -9999`)
* `lum_grass_classes.csv` (`12` grassland LUM classes `15`..`26`)
* `pasture_band_catalogue.csv` (`24` canonical `snake_case` pasture COG bands, `FLT4S`, `NAflag = -9999`)
* `pasture_reference_constants.csv` (`18` IPCC / stoichiometry constants)
* `nuts2_2021_to_2016_crosswalk.csv` (`13` NUTS 2021 -> 2016 mappings incl. `UKN1 -> UKN0`)
* `nuts2_legacy_to_2016_crosswalk.csv` (`58` NUTS 2006/2010/2013 -> 2016 mappings incl. `FI`, `UK`, `FR`, `PL`, `EL`, `IT`, `SI`, `DE`)
* `config/variants.csv` (Principle 15 declared variant table: `main`, `gamma_nuts2`, `gwp_ar5`, `unfccc_tier2`)
* `docs/output_sidecar.schema.json` (formal JSON Schema Draft 2020-12 for 9-group output sidecars)

---

## 4. Traced Unified Spatial Mapping & Shared-Drive Trial Run (`b009b01`, `2026-11-21`)

Executed via `TASK=trial bash entrypoint.sh` (`2026-11-21T12:29:26Z` to `2026-11-21T12:34:09Z`, Build ID `0bed0435a2e2`, `cascadecore` `0.1.0` vendored at `external/cascade-core`) after staging the unified master mappings and prepared non-LUM inputs onto the mounted `ibiom` Accelerator drive (`/Users/leopoldringwald/accelerator/mnt/ibiom/Data/preprocessed_data/iBIOM_CropMapping_input`).

### 4.1 Effective Inputs & Spatial Crosswalks Traced

| Stage / Role | Component | Effective Source Traced | Match / Status |
| :--- | :--- | :--- | :--- |
| LUM 100 m Start Raster | Hosted BigTIFF COG (`2018`) | `/Users/leopoldringwald/accelerator/mnt/ibiom/iBIOM_Explorer/Land_use_and_management/2018/ibiom_LUM_europe_100m_2018.tif` | Matches WKUBE `/mnt/wdrv/iBIOM_Explorer/Land_use_and_management` |
| Unified 1 km Grid Mapping | Master spatial table (`6,387,095` cells) | `input/mappings/ibiom_master_spatial_mapping_1km.parquet` (`MD5 552b59d7dafe88879dde37ce97754907`; staged copy `223M` on `SHARED_INPUT_DIR`) | Unified (`use_unified_spatial_map = TRUE`) |
| 1 km x GLOBIOM Crosswalk | Fractional 5-arcmin `globiom_simu_id` map | `input/mappings/ibiom_master_xwalk_1km_globiom.parquet` (`169M`; staged onto `SHARED_INPUT_DIR`) | Used in `p15_aggregate_simu_lu.R` (`2,595` rows) |
| EPIC Grassland Params | Prepared `LUM15..26` biophysical table | `input/EPIC/EPIC_grass_params.parquet` (`MD5 b5fa68c78c69c3c3d3bfa9e44de9fb6e`; staged onto `SHARED_INPUT_DIR`) | Synced |
| FAOSTAT & Eurostat Priors | National livestock accounts & NUTS2 priors | `input/targets/pasture/{faostat_national_accounts,eurostat_priors_*}.parquet` (staged onto `SHARED_INPUT_DIR`) | `100%` NUTS2 prior coverage |

### 4.2 Traced Conservation Totals (`output/pasture_v1/report/country_summary.csv`)

Across `65` ledger rows in `output/pasture_v1/report/conservation_ledger.csv`, the maximum absolute relative deviation is `9.92e-14`, and all `20` extensive `FLT4S` COG bands (`1km`) match `cell_summary` within `1.30e-09`:

| `nuts0_id` | `year` | `pasture_area_ha` | `forage_dm_t` | `lsu_total` | `ghg_livestock_co2e_t` | `ghg_pasture_soil_co2e_t` | `ghg_total_co2e_t` | `ipf_iterations` | `cog_vs_tbl` |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `AT` | `2018` | `975,858` | `2,905,335.29` | `1,771,317.0` | `5,533,154.10` | `-796,546.25` | `4,736,607.85` | `23` | `6.26e-10` |
| `ES` | `2018` | `5,597,638` | `9,803,184.48` | `7,721,263.0` | `22,085,232.90` | `-4,000,297.68` | `18,084,935.22` | `31` | `6.10e-10` |
| `NL` | `2018` | `733,296` | `4,896,263.76` | `3,447,100.0` | `12,014,912.70` | `-799,527.23` | `11,215,385.47` | `51` | `1.30e-09` |

### 4.3 Refreshed Output Artifacts (`output/pasture_v1/`)

* **Country Atomic Bundles:** `pasture_{AT,ES,NL}_2018_pasture_v1.rds`
* **Country Spatial Outputs (`1km` + 9-group JSON sidecars):** `country_res/pasture_v1_pasture_1km_{AT,ES,NL}_2018.{tif,gpkg,parquet}` (+ `.json`)
* **EU Aggregated Bundle & Parquets:** `aggregated/pasture_v1_pasture_aggregated.rds`, `pasture_v1_pasture_{cell_all,lum_all,species_alloc,country_summary,nuts2_summary,species_summary}.parquet` (+ `.json`)
* **EPIC & GLOBIOM SimU Aggregations:** `simu_res/pasture_v1_pasture_simu_res.rds`, `pasture_v1_pasture_{simu_lum,simu_total,globiom_simu}.parquet` (+ `.json`)
* **Benchmarks, Manifests & Report:** `pasture_run_manifest.{rds,json}`, `entrypoint_manifest.json`, `report/pasture_v1_pasture_run_report.{html,md}`, `report/{country_summary,species_targets_fulfilment,conservation_ledger,fallbacks_log}.csv`, `report/performance_*.{csv,parquet}` (`pasture_performance_summary.rds`, `pasture_report_objects.rds`)

---

## 5. Traced 5-Year Centered FAOSTAT Reference Run (`b009b01`, `2026-11-22`)

Executed via `TASK=trial bash entrypoint.sh` (`2026-11-22T09:32:04Z` to `2026-11-22T09:36:53Z`, Build ID `bd6843944ea5`, `cascadecore` `0.1.0` vendored at `external/cascade-core`) after switching [`codes/support/prep_faostat_accounts.R`](codes/support/prep_faostat_accounts.R) to 5-year centered FAOSTAT averaging (`2000` -> `1998–2002`, `2010` -> `2008–2012`, `2018` -> `2016–2020`) matching cropland `faostat_avg_1998_2002.{rds,csv}` (`MD5 4e1bab52d5058ed856ce8eb6b16785f3` on `faostat_national_accounts.parquet`).

### 5.1 Reference Files Written & Staged

* `input/targets/pasture/faostat_livestock_avg_{1998_2002,2008_2012,2016_2020}.{rds,csv,parquet}` (`2,072` rows each across `27` EU-27+UK countries excluding `CY`, domains `EK`, `EMN`, `GLE`, `QCL`, + `.parquet.json` sidecars)
* `input/targets/pasture/faostat_livestock_{2000,2010,2018}.{rds,csv}` single-year snapshots
* `input/targets/pasture/faostat_national_accounts.{parquet,rds}` (`324` rows = `27` countries × `3` target years × `4` species, carrying `year_window`), staged onto `/Users/leopoldringwald/accelerator/mnt/ibiom/Data/preprocessed_data/iBIOM_CropMapping_input/targets/pasture/`

### 5.2 Traced Conservation Totals (`output/pasture_v1/report/country_summary.csv`, `2016–2020` 5-Year Means)

Across all `65` checks in `output/pasture_v1/report/conservation_ledger.csv`, the maximum absolute relative deviation is `8.06e-14`, and COG-vs-table deviations remain `<= 9.38e-10`:

| `nuts0_id` | `year` (`window`) | `pasture_area_ha` | `forage_dm_t` | `lsu_total` | `ghg_livestock_co2e_t` | `ghg_pasture_soil_co2e_t` | `ghg_total_co2e_t` | `ipf_iterations` | `cog_vs_tbl` |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `AT` | `2018` (`2016–2020`) | `975,858` | `2,905,335.29` | `1,768,177.1` | `5,521,637.34` | `-796,546.25` | `4,725,091.09` | `160` | `5.30e-10` |
| `ES` | `2018` (`2016–2020`) | `5,597,638` | `9,803,184.48` | `7,703,009.2` | `21,982,908.00` | `-4,000,297.68` | `17,982,610.32` | `43` | `6.10e-10` |
| `NL` | `2018` (`2016–2020`) | `733,296` | `4,896,263.76` | `3,630,934.0` | `12,655,814.34` | `-799,527.23` | `11,856,287.11` | `38` | `9.38e-10` |

---

## 6. Principle 14.4 Pipeline Lineage Table (Effective vs. Planned)

**Verification date:** `2026-12-09` | **Branch:** `iBIOM_v2` | **Suite / Reference runs:** `all-2000` (`#23249`), `all-2010` (`#23266`), `all-2018` (`#24037`), plus local `2026-12-09` spatial rebuild & regression suite (`tests/run_all_tests.R`).

| Stage | Component | Kind (model / repo / dataset / cache / env) | Effective source (resolved path, URL, package location) | Version / commit / checksum | How loaded (package, submodule, `source()`, side-load, fallback, cache) | Evidence (run ID, manifest or log line) | Planned source (configuration / docs) | Match |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `prep_master_spatial_mapping` | Upstream 1 km master spine | dataset | `../cascadinggamble-core/data/aux_files/one_kmID_master_mapping_2026-11-27c.parquet` | `SHA-256 f8eeb16778398ad4636eb196cc9918b911c9253651ed66e8eefdda227793a033` | Pinned filename (`MASTER_SPATIAL_UPSTREAM_FILE`), `arrow::read_parquet()` | `input/mappings/ibiom_master_spatial_mapping_1km.parquet.json` (`2026-12-09T13:49:04Z`) | `SOURCES.md` §3 (`2026-11-27c`) | Yes |
| `prep_master_spatial_mapping` | Legacy EPIC `simu_id` & coastal union | dataset | `input/mappings/one_km_to_lower_resolution_mapping_NUTS_2016_imputed.rds` | `4,927,404` rows (`CY` absent; `epic_simu_id_imputed` borrows `EL`) | `resolve_input_path()`, `readRDS()` (`nuts2_id` overwrite removed) | `prep_master_spatial_mapping.R` log (`2026-12-09`) & `test_unified_spatial_mapping_and_100m.R` Gate 3 (`99.82%` LAMA agree) | `SOURCES.md` §3 | Yes (caveat: `CY` imputed) |
| `09_area_matching` / `p09` | Downscaling & 2D IPF engine | model / repo | `external/cascade-core` (local dev/tests) / installed `cascadecore` (WKUBE) | `v0.1.0`; submodule pin via `CASCADE_CORE_COMMIT` / `IBIOM_GIT_COMMIT` | `ensure_cascade_engine()` (`devtools::load_all` or `library(cascadecore)`) | `tests/run_all_tests.R` (`2026-12-09`); WKUBE rerun pending for env-var commit propagation | `Dockerfile` + `wkube.py` | Pending WKUBE rerun (verified locally) |
| `05` / `p05` | 100 m LUM start raster (`2000, 2010, 2018`) | dataset | `/mnt/wdrv/iBIOM_Explorer/Land_use_and_management/<year>/ibiom_LUM_europe_100m_<year>.tif` | BigTIFF COG v1.0.0 (`DOI: 10.5281/zenodo.21787459`) | `resolve_lum_raster()` + `check_file_hydrated()` | `#23249`, `#23266`, `#24037` manifests | `SOURCES.md` §1 (`LUM_DIR`) | Yes |
| `07` / `p07` | EPIC cropland & grassland tables | dataset | `input/EPIC/EPIC_yields.rds`, `EPIC_grass_params.parquet`, `EPIC_grass_simu_ref.parquet` | `178,518` crop SimUIDs; `352,845` grass SimUIDs (`dOCPD` zeroed count in sidecar) | `resolve_input_path()` + `readRDS()` / `read_parquet()` | `EPIC_grass_params.parquet.json`; `#23249`–`#24037` | `SOURCES.md` §2, §6 | Yes |
| `08` / `p04` | FAOSTAT 5-yr targets & livestock accounts | dataset | `input/targets/faostat_avg_*.rds`, `input/targets/pasture/faostat_national_accounts.parquet` | `324` rows (`1998–2002`, `2008–2012`, `2016–2020`, `MD5 4e1bab52...`) | `resolve_input_path()` + `readRDS()` / `read_parquet()` | `#23249`, `#23266`, `#24037` manifests | `SOURCES.md` §4 | Yes |
| `p09` / `p10` | Eurostat FSS, milk & EW-MFA priors | dataset | `input/targets/pasture/eurostat_priors_{nuts2_livestock,nuts2_milk,nat_mfa}.parquet` | `ef_lsk_*`, `agr_r_milkpr`, `env_ac_mfa` (`NUTS 2016` harmonized excl. `IE`) | `read_parquet()` + `harmonize_legacy_nuts2_to_2016()` | `2026-12-09` NUTS2 check (`100%` `LT/HU/PL/FI/metro-FR/UK-2018`; `IE` `0%` logged) | `SOURCES.md` §5 | Yes (`IE` logged) |
| `06` / `10` | Storm crop priors & AQUASTAT/Bonn irrigation | dataset | `input/priors/`, `input/irrigation/AQUASTAT_irri.csv` | `26` Storm bands; `38` AQUASTAT crop mappings | `resolve_input_path()` (`HOME=/tmp` avoids NFS hang in `tests/`) | `#23249`, `#23266`, `#24037` | `SOURCES.md` §7, §8 | Yes |
| `17_unified_agri_emissions` | Unified cropland + pasture GHG | model / script | `codes/17_unified_agri_emissions.R` + `codes/support/fun_agri_ghg.R` | IPCC 2019 Tier 1 + AR6/AR5/AR4 (`unified_agri_emissions_manifest.json`) | `entrypoint.sh` (`TASK=all`) | `tests/test_pipeline_regressions.R` `[19]` (`2026-12-09`); WKUBE rerun pending | `entrypoint.sh` | Pending WKUBE rerun (verified locally) |
