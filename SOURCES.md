# Data Source Cards (`SOURCES.md`)

Provenance registry for all raw exogenous datasets shared across `calibra-eu-agrigrid` (`CALIBRA-EU-AgriGrid`). Raw files reside read-only under `input/` or `SHARED_INPUT_DIR`.

---

## 1. LAMASUS / iBIOM 100 m Land Use and Management (LUM) Rasters

| Field | Value |
| :--- | :--- |
| **Name / Provider** | LAMASUS Land Use and Management (LUM) 100 m Geodatabase — `ibiom_LUM_europe_100m_<year>.tif` v1.0.0 (`DOI: 10.5281/zenodo.21787459`, IIASA / LAMASUS Horizon Europe) |
| **Access / Origin** | **Primary (IIASA Accelerator `ibiom` storage):** `iBIOM_Explorer/Land_use_and_management/<year>/ibiom_LUM_europe_100m_<year>.tif` (`/mnt/wdrv/...` in WKUBE; `~/accelerator/mnt/ibiom/...` via `accli mount start ibiom`).<br>**Local fallback:** `input/LUM_data/LUM_<year>.tif`. |
| **Coverage** | Europe (`[-55.5, 24.5, 61.0, 72.1]`, `EPSG:3035` extent `[918900, 916700, 6552100, 5440900]`); snapshots `2000`, `2010`, `2018`; 100 m pixel (`1 ha = 0.01 km2`) |
| **CRS & Format** | ETRS89-extended / LAEA Europe (`EPSG:3035`); BigTIFF Cloud-Optimized GeoTIFF (`II+`, `0x49 0x49 0x2b 0x00`) |
| **Definitions** | Categorical land-use/management classes: pasture/grassland `15..25` (`G1..G11`), unmanaged grassland `26` (`G12`), arable energy levels `2001..2005` (`A1..A5`), permanent crops `3001..3005` (`P1..P5`), heterogeneous grassland `4012..4013` (`C1/C2`), leftover grassland `40000`. |
| **Files** | Hosted COGs (`iBIOM_Explorer/Land_use_and_management/`): `ibiom_LUM_europe_100m_{2000,2010,2018}.tif` (`189M` / `192M` / `192M`), plus `.yaml` and `.qml`; local fallback `input/LUM_data/LUM_{2000,2010,2018}.tif` (`99M`–`101M`) & `LUMClasses.xlsx`. |

---

## 2. EPIC-IIASA Grassland Forage Yield, Soil Externalities & Reference Tables

| Field | Value |
| :--- | :--- |
| **Name / Provider** | EPIC-IIASA Grassland Simulations for LAMASUS (IIASA, Juraj Balkovic et al.) |
| **Access / Origin** | Staged under `input/EPIC/Grassland/` (processed standalone via [`codes/support/prep_epic_grass.R`](codes/support/prep_epic_grass.R) into canonical Apache Parquet + `.json` sidecars) |
| **Coverage** | `352,845` EU Simulation Units (`simu_id`); `12` grassland LUM classes (`15`..`26`, `4,234,140` rows) + `REF` scenario + `GRS_LUM_AreaHa_BySimUID.txt` (`X15`..`X26`, `GRS.Area`) |
| **Definitions** | `yldf_t_dm_ha` (`t DM/ha/yr`), `ocpd_t_c_ha` (`t C/ha`), `docpd_t_c_ha_yr` (`t C/ha/yr`), `nfert_kg_ha` (`kg N/ha/yr`), `fco_kg_c_ha` (`kg C/ha/yr`), `rsdc_kg_c_ha` (`kg C/ha/yr`), `epic_area_ha`, plus `REF` benchmark (`EPIC_grass_simu_ref.parquet`). |

---

## 3. 1 km EEA Reference Grid to `simu_id` & NUTS Mapping

| Field | Value |
| :--- | :--- |
| **Name / Provider** | `cascadinggamble-core` Unified 1 km Master Mapping (`one_kmID_master_mapping_2026-11-27c.parquet`) + LAMASUS 1 km Grid to SimUID & NUTS 2016 Imputed Mapping (IIASA WP5) |
| **Access / Origin** | Built deterministically via [`codes/support/prep_master_spatial_mapping.R`](codes/support/prep_master_spatial_mapping.R) from pinned `../cascadinggamble-core/data/aux_files/one_kmID_master_mapping_2026-11-27c.parquet` (`SHA-256 f8eeb16778398ad4636eb196cc9918b911c9253651ed66e8eefdda227793a033`) + `input/mappings/one_km_to_lower_resolution_mapping_NUTS_2016_imputed.rds` (`4,927,404` cells supplying `pnt_id` and `epic_simu_id`), plus `LAMA_NUTS_EPIC_SimUID.rds`. |
| **Coverage & CRS** | `6,387,084` `27c` cells + `11` extra coastal cells = `6,387,095` unique 1 km cells (`grid_id`, `EPSG:3035`, `x_laea_m`, `y_laea_m`) across `48` `NUTS0` regions (`CAPRI_covered`, `GLOB_NUTS3`, multi-resolution `eea_{2..200}km_id`). **Caveat:** Cyprus (`CY`) has `0` direct EPIC `simu_id` rows in `NUTS_2016_imputed.rds` and `LAMA_NUTS_EPIC_SimUID.rds`, so `epic_simu_id_imputed` borrows nearest Greek (`EL`) SimUIDs across the Mediterranean (flagged in `epic_simu_imputed == TRUE`). |

---

## 4. FAOSTAT Bulk Europe Datasets (Livestock, Production, Manure & Emissions)

| Field | Value |
| :--- | :--- |
| **Name / Provider** | FAOSTAT (Food and Agriculture Organization of the United Nations) — Domains `QCL`, `GLE`, `EMN`, `EK` |
| **Access / Licence** | Bulk Europe downloads (`https://bulks-faostat.fao.org/production/*.zip`), archived read-only in `input/targets/pasture/faostat_raw/` (CC BY-NC-SA 3.0 IGO), processed via [`codes/support/prep_faostat_accounts.R`](codes/support/prep_faostat_accounts.R). |
| **Temporal Averaging** | 5-year centered reference windows matching cropland `faostat_avg_1998_2002`: `2000` (`1998–2002`, note `BE`/`LU` average over available `2000–2002` post-union split), `2010` (`2008–2012`), and `2018` (`2016–2020`). Single-year snapshots `faostat_livestock_{2000,2010,2018}.{rds,csv}` are exported alongside `faostat_livestock_avg_{1998_2002,2008_2012,2016_2020}.{rds,csv,parquet}` (`Area, Item, Element, Unit, Mean_Value, ...`) and the `324`-row model accounting table `faostat_national_accounts.{parquet,rds}` (cattle LSU harmonized consistently to FAOSTAT `EK`: `0.90` EU-15 / `0.60` Eastern EU + MT; `0.10` sheep & goats). Cropland 5-year centered targets `faostat_avg_{1998_2002,2008_2012,2016_2020}.{rds,csv}` are reproducibly generated via [`codes/support/prep_cropland_faostat_targets.R`](codes/support/prep_cropland_faostat_targets.R) from `Production_Crops_Livestock_E_All_Data.zip` so all 28 EU-27+UK countries (including Cyprus, which UN geoscheme places in Western Asia) have year-matched targets. |
| **Files** | `Production_Crops_Livestock_E_All_Data.zip`, `Production_Crops_Livestock_E_Europe.zip`, `Emissions_livestock_E_Europe.zip`, `Environment_LivestockManure_E_Europe.zip`, `Environment_LivestockPatterns_E_Europe.zip`. |

---

## 5. Eurostat Spatial Priors & EW-MFA Benchmark (via `eurostat` API)

| Field | Value |
| :--- | :--- |
| **Name / Provider** | Eurostat (`ef_lsk_bovine`, `ef_lsk_sheep`, `ef_lsk_goats`, `agr_r_milkpr`, `env_ac_mfa`) via [`codes/support/prep_eurostat_priors.R`](codes/support/prep_eurostat_priors.R) |
| **Access / Licence** | Eurostat Dissemination API (`eurostat` R package `4.0.0`, CC BY 4.0), cached to `input/targets/pasture/eurostat_priors_nuts2.rds` & `.parquet` tables. |
| **Crosswalk** | NUTS 2021 codes (`HR02/05/06`, `PL91/92`, `LT01/02`, `HU11/12`, `NO08/09/0A`, `UKN1->UKN0`) harmonized via `codes/support/dictionaries/nuts2_2021_to_2016_crosswalk.csv`; legacy NUTS 2006/2010/2013 codes (`FR21..83`, `EL11..25`, `ITD/E`, `PL11/31..34`, `SI01/02`, `DE41/42/D1/D3`, `FI13/1A/18`, `UKD2/5`, `UKM2/3`, `UKN1->UKN0`) via `codes/support/dictionaries/nuts2_legacy_to_2016_crosswalk.csv`. `prep_eurostat_priors.R` preserves Eurostat suppression/estimate flags (`keepFlags = TRUE`) and writes `eurostat_fss_mapping_log.csv`. **Caveat:** Ireland (`IE`) FSS remains in NUTS 2013 (`IE01/IE02`) vs NUTS 2016/2021 (`IE04/IE05/IE06`) due to a many-to-many county redraw; logged explicitly as `eurostat_nuts2_prior_absent` and falls back to national species shares. |

---

## 6. EPIC-IIASA Cropland Yields, Soil Carbon & N Externalities

| Field | Value |
| :--- | :--- |
| **Name / Provider** | EPIC-IIASA Cropland Simulations for LAMASUS (IIASA, Juraj Balkovic et al.) |
| **Access / Origin** | Staged under `input/EPIC/` (`EPIC_yields.rds`, `YLDG/LAMASUS_EPIC_Cropland_*_mean_YLDG.txt`, `OCPD/LAMASUS_EPIC_Cropland_*_mean_dOCPD.txt`, `Externalities/`, `Auxiliary/EPIC_LUMs_Areas.txt`, `DM_content.csv`). |
| **Coverage** | `178,518` EU `simu_id` units across `M1.rf..M5.rf` and `M5.ir` management classes (`100%` of SimUIDs resolve in `ibiom_master_spatial_mapping_1km.parquet`). |
| **Definitions** | `yield_t_ha` (crop dry/fresh yield), `n_fert_kg_ha` (`FTN`, kg N/ha/yr), `irri_water_mm` (`IRGA`, mm/yr), `soc_t_c_ha` (`OCPD`, t C/ha), `soc_flux_t_c_ha_yr` (`dOCPD`, t C/ha/yr). Cropland proxies mapped via `codes/support/dictionaries/crop_crosswalk_epic.csv`. |

---

## 7. EU Probabilistic 1 km Crop-Share Priors (Baumert et al., 2025)

| Field | Value |
| :--- | :--- |
| **Name / Provider** | *Yearly probabilistic crop type maps for the EU (1990–2018)* — expected crop-share rasters (Baumert, J., Heckelei, T., & Storm, H., 2025, *Data in Brief*, 60, 111472, `DOI: 10.1016/j.dib.2025.111472`; Zenodo `DOI: 10.5281/zenodo.14409497`, version `10.5281/zenodo.14409498`; methodology: Baumert et al., 2024, *Ecological Informatics*, `DOI: 10.1016/j.ecoinf.2024.102836`; University of Bonn) |
| **Access / Origin** | Staged under `priors/new/EU_expected_crop_shares_{2000,2010,2018}.tif` (band index dictionary in `codes/support/dictionaries/storm_prior_bands.csv`). |
| **Coverage & CRS** | `1` weight band + `25` CAPRI-aligned crop bands (`26` bands total) aligned to `EPSG:3035` 1 km EEA grid (`100 m` LUM `2001..2005` supply total arable capacity; Baumert et al., 2025 supply crop-share spatial priors for `cascadecore::downscale()` and `FARA`/`ROOF` arable-fodder weights). |

---

## 8. ECIRA / AQUASTAT Irrigation Maps & Targets

| Field | Value |
| :--- | :--- |
| **Name / Provider** | ECIRA (*European Crop-specific Irrigated Area*, total irrigated area layer `Total_IR_A`; Zhu, W., Baumert, J., Storm, H., Heckelei, T., & Siebert, S., 2025, *Scientific Data*, `DOI: 10.1038/s41597-025-05628-y`, Zenodo `DOI: 10.5281/zenodo.13836971`; Univ. of Bonn & Univ. of Göttingen) + FAO AQUASTAT |
| **Access / Origin** | Staged under `input/targets/AQUASTAT_irri.csv` (national crop-level irrigated area targets) and `irrigation_Bonn/Total_IR_A_{2010..2020}.tif` (`1 km`, `EPSG:3035`, `2010–2020`, `2010` carried back to `2000`); crop mapping via `codes/support/dictionaries/aquastat_crop_crosswalk.csv`. |
| **Definitions** | `max_irri_km2` caps cell-level `M5.ir` feasibility; Stage 10 matches national `target_irri_km2` up to `pmin(max_irri_km2, target_irri_km2)` with deviations logged in `targets_irrigation_by_country_crop.csv`. |

---

## 9. GLOBIOM 5-Arcmin SimU & Land-Use Crosswalk

| Field | Value |
| :--- | :--- |
| **Name / Provider** | GLOBIOM-EU 5-arcmin Simulation Unit & Land-Use Unit Crosswalk (`cascadinggamble-core`) |
| **Access / Origin** | Built into `input/mappings/ibiom_master_xwalk_1km_globiom.parquet` by [`codes/support/prep_master_spatial_mapping.R`](codes/support/prep_master_spatial_mapping.R) from `one_kmID_master_mapping_2026-11-27c.parquet` (`GLOBIOM_full_mapping.rds`, `GLOBIOM_SimUID_raster`). |
| **Coverage & Conservation** | `14,710` GLOBIOM SimUIDs and `1,005` `(country, LUID, AEZ)` zones; fractional `area_share_of_1km_cell` sums to `1.0` (`max_abs_err = 2.22e-16`) per mapped 1 km cell. Coastal/island INSPIRE cells outside the 5-arcmin mask are logged as `globiom_xwalk_unmapped_cells`. |
