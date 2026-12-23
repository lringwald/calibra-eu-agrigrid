---
writing:
  genre: lu-report
  spelling: en-US
  tier: working-draft
suite_id:
  - ibiom_2000_fodder_20261218_0346042
  - ibiom_2010_fodder_20261218_0346042
  - ibiom_2018_fodder_20261218_0346042
git_commit: "0346042a6f94ed827d0d953c2da9a5e2e6798388"
---

> **Working draft (`v1.2.1`, commit `0346042`):** Technical methodology reference; result values are sourced from the `20261218_0346042` runs, pending registry/macro integration for external publication.

# `CALIBRA-EU-AgriGrid` Methodology (`v1.2.1`, Option A)

**Repository:** `calibra-eu-agrigrid` (branch `iBIOM_v2`, commit `0346042`, `cascadecore` `v0.1.0`)  
**Spatial Domain & Grid:** EU-27 + UK (`28` countries), `1 km` ETRS89-extended / LAEA Europe (`EPSG:3035`, `6,387,095` grid cells)  
**Reference Snapshots:** `2000` (`1998–2002`), `2010` (`2008–2012`), `2018` (`2016–2020`)  
**Primary Modules:** Cropland (`main.R`), Pasture & Ruminant Livestock (`main_pasture.R`), and Unified Agricultural GHG (`codes/17_unified_agri_emissions.R`)

---

## 1. Overview & Coupled Pipeline Architecture

`CALIBRA-EU-AgriGrid` is a harmonized, mass-conserving spatial downscaling framework that disaggregates national agricultural accounts (crops, irrigated area, ruminant herds, milk/meat production, and agricultural greenhouse gas fluxes) onto a unified `1 km` European reference grid (`EPSG:3035`) and aggregates them consistently onto EPIC Simulation Units (`simu_id`) and GLOBIOM-EU 5-arcmin zones.

The pipeline executes three coupled stages via `entrypoint.sh` (`TASK=all`):

```mermaid
flowchart TD
    LUM["100 m LUM Rasters (2000, 2010, 2018)"] --> C05["05: Cropland Startmap (LUM 2001-2005)"]
    LUM --> P05["p05: Grassland Startmap (LUM 15-26, 4012, 4013)"]
    SPINE["1 km Master Grid Spine (6,387,095 cells)"] --> C05
    SPINE --> P05

    C05 --> C09["09: Crop Area Downscaling (cascadecore::downscale)"]
    PRIOR["Baumert et al. (2025) 1 km Crop-Share Priors"] --> C09
    FAO_C["FAOSTAT 5-yr Crop Targets (QCL)"] --> C09

    C09 --> C10["10: Irrigation Matching (ECIRA + AQUASTAT)"]
    ECIRA["ECIRA Total_IR_A Rasters (2010-2020)"] --> C10
    AQUA["AQUASTAT_irri.csv (+/-5 yr window)"] --> C10

    C10 --> C11["11: Yield Shifter & Cropland GHG (EPIC + IPCC 2019)"]
    C09 -.->|"OthAgr residual + Baumert FARA+ROOF"| P07

    P05 --> P07["p07: EPIC Grassland Params + Arable Fodder (LUM 99)"]
    MFA["Eurostat EW-MFA MF1221 Cap"] --> P07
    P07 --> P09["p09: Carrying Capacity (gamma_c) & 2D IPF (cascadecore::fienberg)"]
    EURO["Eurostat NUTS2 Priors (ef_lsk_*, agr_r_milkpr)"] --> P09
    FAO_L["FAOSTAT 5-yr Livestock Accounts (EK/GLE/EMN/QCL)"] --> P09

    P09 --> P10["p10: Milk & Meat Reconciliation"]
    EURO --> P10
    P10 --> P11["p11: Livestock & Pasture Soil GHG Accounting"]

    C11 --> S17["17: Unified Agricultural GHG (AR6/AR5/AR4)"]
    P11 --> S17
```

---

## 2. Spatial Spine, Input Datasets & Crosswalks

### 2.1 Master `1 km` Grid Spine & GLOBIOM Crosswalk
- **Master `1 km` Grid (`ibiom_master_spatial_mapping_1km.parquet`):** Built deterministically (`codes/support/prep_master_spatial_mapping.R`) from `one_kmID_master_mapping_2026-11-27c.parquet` and `one_km_to_lower_resolution_mapping_NUTS_2016_imputed.rds`. Contains `6,387,095` unique `1 km` cells (`grid_id`, `x_laea_m`, `y_laea_m`, `EPSG:3035`) with `NUTS0`, `NUTS2` (2016), `NUTS3`, and EPIC `simu_id` assignments.
  - *Imputation flag:* Coastal/border cells without a direct `1 km` EPIC `simu_id` carry `epic_simu_id_imputed` from nearest-neighbor matching (`epic_simu_nn_imputed` logged in `fallbacks_log.csv`). Cyprus (`CY`) has no direct EPIC `simu_id` rows and borrows nearest Greek (`EL`) SimUIDs across the Mediterranean.
- **GLOBIOM 5-Arcmin Crosswalk (`ibiom_master_xwalk_1km_globiom.parquet`):** Maps `1 km` grid cells to `14,710` GLOBIOM SimUIDs and `1,005` `(country, LUID, AEZ)` zones using fractional `area_share_of_1km_cell` summing to `1.0` (`max_abs_err = 2.22e-16`). Unmapped coastal/island INSPIRE cells outside the 5-arcmin mask are logged as `globiom_xwalk_unmapped_cells`.

### 2.2 `100 m` Land Use & Management (LUM) Rasters
- **Source:** LAMASUS / iBIOM `100 m` LUM GeoTIFFs (`ibiom_LUM_europe_100m_{2000,2010,2018}.tif`, `DOI: 10.5281/zenodo.21787459`, `EPSG:3035`, `1 pixel = 1 ha = 0.01 km²`).
- **Cropland classes:** `2001–2005` (`M1.rf`–`M5.rf` rainfed management intensity tiers; `M3.rf` maps to `HI` per upstream `iBIOM_v2` convention in `codes/support/dictionaries/lum_crop_classes.csv`).
- **Pasture & grassland classes (`v1.1` Option A):** `lum_grass_map = c(15:26, 4012L, 4013L)`, keeping leftover grassland `40000` excluded (`codes/support/dictionaries/lum_grass_classes.csv`). `lum_class = 99` represents arable fodder / temporary grassland (`OthAgr`).

### 2.3 EPIC-IIASA Biophysical Tables & Proxy Mappings
- **EPIC Cropland (`input/EPIC/EPIC_yields.rds`):** `178,518` EU `simu_id` units across `M1.rf`–`M5.rf` and `M5.ir`, providing crop yields (`yield_t_ha`), synthetic N fertilizer (`n_fert_kg_ha`, `FTN`), irrigation water requirement (`irri_water_mm`, `IRGA`), soil organic carbon stock (`soc_t_c_ha`, `OCPD`), and annual SOC flux (`soc_flux_t_c_ha_yr`, `dOCPD`). Nine non-simulated crops are mapped via `codes/support/dictionaries/crop_crosswalk_epic.csv`:
  - `Srgh`, `Mill`, `SugC` → `Corn`
  - `BeaD`, `ChkP`, `Gnut` → `Soya`
  - `Cott` → `Sunf`
  - `Cass`, `SwPo` → `Pota`
- **EPIC Grassland (`input/EPIC/EPIC_grass_params.parquet`):** `352,845` EU `simu_id` units across `12` native grassland classes (`LUM 15–26`) organized into five biophysical intensity tiers:
  1. Tier 1 Very High (`15, 19`, median `4.79 t DM/ha`)
  2. Tier 2 High (`16, 20`, median `3.70 t DM/ha`)
  3. Tier 3 Moderate (`17, 21, 25`, median `2.55 t DM/ha`)
  4. Tier 4 Low/Extensive (`18, 22, 23, 24`, median `1.31 t DM/ha`)
  5. Tier 5 Unmanaged (`26`, median `0.07 t DM/ha`)
- **Option A Heterogeneous Grassland Proxy Mapping (`p03_load_shared_pasture.R`):** Because EPIC does not simulate `LUM 4012` (`het_grass_int`, C1) and `LUM 4013` (`het_grass_ext`, C2) natively, Option A assigns explicit, audited proxies (logged as `epic_grass_proxy_mapping`):
  - `LUM 4012` (`het_grass_int`): inherits EPIC **Tier 3 Moderate (`LUM 17`)** parameters (`grazing_mode = "direct_pasture"`, `allow_synth_nfert = TRUE`).
  - `LUM 4013` (`het_grass_ext`): inherits EPIC **Tier 4 Extensive (`LUM 18`)** parameters with `grazing_mode = "direct_pasture"`, `allow_synth_nfert = FALSE`, and `nfert_synth_est_kg_ha = 0`.
  - `LUM 26` (`unmanaged_grass`): uses **native EPIC `LUM 26`** parameters (`grazing_mode = "unmanaged"`, `allow_synth_nfert = FALSE`).

### 2.4 Statistical Targets & Spatial Priors
- **FAOSTAT 5-Year Centered Targets (`QCL`, `GLE`, `EMN`, `EK`):** Averaged over `1998–2002` (`2000`), `2008–2012` (`2010`), and `2016–2020` (`2018`). Cattle LSU factors follow FAOSTAT `EK` (`0.90` EU-15, `0.60` Eastern EU + `MT`; `0.10` sheep & goats).
- **EU Probabilistic `1 km` Crop-Share Priors (Baumert et al., 2025):** `EU_expected_crop_shares_{2000,2010,2018}.tif` (`1` weight band + `25` CAPRI-aligned crop bands, `EPSG:3035`, Univ. of Bonn; *Data in Brief*, 60, 111472, `DOI: 10.1016/j.dib.2025.111472`; Zenodo `DOI: 10.5281/zenodo.14409497`; methodology: Baumert et al., 2024, *Ecological Informatics*, `DOI: 10.1016/j.ecoinf.2024.102836`; band index in `codes/support/dictionaries/storm_prior_bands.csv`).
- **Irrigation Targets & Suitability:** `AQUASTAT_irri.csv` (`aquastat_crop_crosswalk.csv`) + ECIRA `Total_IR_A_<year>.tif` (`2010–2020`, `EPSG:3035`; Zhu et al., 2025, `DOI: 10.1038/s41597-025-05628-y`, Zenodo `DOI: 10.5281/zenodo.13836971`).
- **Eurostat NUTS2 Priors, Fodder/Fallow & EW-MFA (`eurostat` API):** `ef_lsk_bovine`, `ef_lsk_sheep`, `ef_lsk_goats`, `agr_r_milkpr`, `apro_cpsh1` (`G0000` arable green fodder, `Q0000` fallow, `ARA` arable land via `codes/support/prep_eurostat_fodder.R` → `eurostat_priors_nat_fodder.parquet`), and `env_ac_mfa` (`MF1221`/`MF1222` converted from 15% moisture to dry matter via `0.85 t DM / t`). Legacy NUTS 2006/2010/2013/2021 codes are harmonized to NUTS 2016 via `nuts2_2021_to_2016_crosswalk.csv` and `nuts2_legacy_to_2016_crosswalk.csv` (including the Ireland NUTS 2013 → 2016 crosswalk).

---

## 3. Module A — Cropland Downscaling (`main.R`, Stages `04–16`)

### 3.1 Startmap & Crop Area Allocation (`05_prepare_startmap.R`, `09_area_matching.R`)
1. `100 m` pixels in `LUM 2001–2005` are aggregated per `1 km` cell and management class (`M1.rf`–`M5.rf`) to define cell-level cropland capacity (`area_km2`).
2. **Infeasibility safeguard:** If national `sum(target_area_km2)` exceeds total LUM cropland capacity (`OthAgr < 0`), all crop targets are scaled down proportionally to `tot_area * (1 - 1e-12)` (`target_area_rescaled_to_lum_cap`).
3. **Prior normalization:** Baumert et al. (2025) `1 km` expected crop-share priors are normalized across active crops + `OthAgr` per cell. If an active crop has zero prior everywhere in a country, a uniform `1e-6` prior is assigned (`zero_prior_uniform_fallback`).
4. **Entropy-minimizing allocation:** `cascadecore::downscale()` solves for cell-level crop areas matching exact national FAOSTAT targets while minimizing KL-divergence from the Baumert et al. (2025) priors; unallocated cropland emerges automatically as `OthAgr`.

### 3.2 Irrigation Matching (`08_prepare_targets.R`, `10_irri_matching.R`)
1. **AQUASTAT targets:** Filters `AQUASTAT_irri.csv` (`Harvested irrigated temporary crop area`) within a **`±5`-year window** around the target year (falling back to all available years if a country has no positive records in `±5` years, logged as `aquastat_all_years_fallback`).
2. **Crosswalk partitioning:** Direct AQUASTAT items (`Wheat`, `Barley`, `Maize`, `Rice`, `Potatoes`, `Sugar beet`, `Sunflower`, `Soybeans`, `Cotton`) are mapped 1:1. Aggregate items (`Other cereals`, `Leguminous crops`, `Other crops`) are split across uncovered GLOBIOM crops in proportion to `target_area_km2`. Each crop's irrigated target is capped at **80% of its national area target** (`aquastat_irri_capped_80pct`).
3. **Spatial allocation (`M5.ir`):** Extracts ECIRA total irrigated area (`Total_IR_A_<year>.tif`; `2000` falls back to `2010` since the ECIRA series begins in `2010`, logged as `irrigation_raster_year_fallback`) at `1 km` cell centroids and allocates irrigated area (`M5.ir`) across cells where the crop is allocated and ECIRA irrigated area is positive, bounded by feasible overlap `pmin(max_irri_km2, target_irri_km2)`.

### 3.3 Production Reconciliation & Cropland GHG (`11_production_matching.R`, `fun_agri_ghg.R`)
1. **Yield shifters:** Raw EPIC yields (`yield_t_ha`) are evaluated over allocated `(grid_id, crop_code, mgmt_class)` cells. A multiplicative national crop shifter `adj_factor = target_prod_kt / raw_prod_kt` scales cell yields so national production matches FAOSTAT `QCL` 100%.
2. **IPCC 2019 Tier 1 Cropland GHG (`compute_cropland_ghg_dt()`):** Computed on active crop rows (`crop_code != "OthAgr"`, `area_ha > 0`) using constants in `codes/support/dictionaries/pasture_reference_constants.csv`:
   - `n_synth_applied_kg = n_fert_kg_ha * area_ha`
   - `co2_soc_t = -soc_flux_t_c_ha_yr * area_ha * (44 / 12)` *(negative = net soil C uptake)*
   - Direct synthetic N2O: `n2o_synth_fert_direct_t = (n_synth_applied_kg / 1000) * 0.010 * (44 / 28)` (`EF1 = 0.010`)
   - Indirect synthetic N2O: `n2o_synth_fert_indirect_t = (n_synth_applied_kg / 1000) * (0.11 * 0.010 + 0.24 * 0.011) * (44 / 28)` (`Frac_GASF = 0.11`, `EF4 = 0.010`, `Frac_LEACH = 0.24`, `EF5 = 0.011`)
   - `ghg_cropland_ex_soc_co2e_t = GWP_N2O * n2o_synth_fert_total_t`
   - `ghg_cropland_co2e_t = co2_soc_t + ghg_cropland_ex_soc_co2e_t`

### 3.4 SimU & GLOBIOM Aggregation (`15_aggregate_simu_lu.R`)
- Aggregates `1 km` cropland allocations, yields, water, N, and GHG to EPIC `simu_id` and streams fractional joins against `ibiom_master_xwalk_1km_globiom.parquet` per country to produce `cropland_globiom_lu.parquet`.

---

## 4. Module B — Pasture, Arable Fodder & Ruminant Livestock (`main_pasture.R`, Stages `p04–p16`)

### 4.1 Grassland Startmap & Class Dictionary (`p05`, `p07`)
`100 m` pixels in `lum_grass_map = c(15:26, 4012L, 4013L)` are aggregated per `(grid_id, lum_class)` and joined to `EPIC_grass_params.parquet` by `(simu_id, lum_class)`. Missing `(simu_id, lum_class)` pairs are imputed using country-by-LUM area-weighted means (with EU-by-LUM fallback), logged as `epic_missing_simuid`.

| `lum_class` | `system_label` | `grazing_mode` | `allow_synth_nfert` | EPIC Source |
|---:|---|---|---:|---|
| `15–18` | `pasture_vhi` .. `pasture_lo` | `direct_pasture` | `TRUE` | Native EPIC `15–18` |
| `19–22` | `grass_vhi` .. `grass_lo` | `mown_grassland` | `TRUE` | Native EPIC `19–22` |
| `23` | `rough_grazing` | `direct_pasture` | `FALSE` | Native EPIC `23` |
| `24` | `silvopastoral` | `direct_pasture` | `FALSE` | Native EPIC `24` |
| `25` | `seminatural_grass` | `direct_pasture` | `FALSE` | Native EPIC `25` |
| `26` | `unmanaged_grass` | `unmanaged` | `FALSE` | Native EPIC `26` |
| `4012` | `het_grass_int` (C1) | `direct_pasture` | `TRUE` | Proxy: EPIC `LUM 17` (Tier 3 Mod) |
| `4013` | `het_grass_ext` (C2) | `direct_pasture` | `FALSE` | Proxy: EPIC `LUM 18` (Tier 4 Ext, synth N = 0) |
| `99` | `arable_fodder` (`OthAgr`) | `arable_fodder` | `FALSE` | Cropland `OthAgr` + Baumert et al. (2025) `FARA+ROOF` + EPIC `19–22` |

### 4.2 Arable Fodder Carrying Capacity (`INCLUDE_ARABLE_FODDER = TRUE`, `lum_class = 99`)
When enabled (`v1.2`), `p07_load_epic_grass.R` supplements permanent grassland with temporary arable fodder without altering cropland area or soil accounting:
1. Reads `OthAgr` cell areas (`area_km2`) from `cropland_alloc.parquet`, bounded per cell to non-pasture capacity (`cap_ha = pmin(oth_area_ha, pmax(0, 100 - perm_ha))`).
2. Sets the national arable fodder area target to Eurostat `apro_cpsh1` `G0000` (`eurostat_priors_nat_fodder.parquet`, 5-year centered windows `2000–2002`, `2008–2012`, `2016–2020`, replacing `2000` `G1000==G2000` duplications in `SE`/`UK` with nearest reliable `2010`), bounded by available unassigned cropland after reserving Eurostat `Q0000` fallow (`max_avail_ha = max(0, sum(cap_ha) - fallow_ha)`).
3. Allocates `target_fod_ha` spatially across `OthAgr` cells via exact capacity-constrained water-filling weighted by Baumert et al. (2025) `FARA + ROOF` shares over arable-only residual bands (`INDU`, `TOBA`, `VEGE`; permanent crops `CITR`, `FRUI`, `OLIV`, `VINY` excluded) with a `1e-3` floor (`w_alloc = pmax(w_fod, 1e-3)`).
4. Assigns EPIC mown-grass forage yields (`LUM 19–22` matched by cropland management tier `M1.rf/M2.rf -> 22`, `M3.rf -> 21`, `M4.rf -> 20`, `M5.rf/M5.ir -> 19`) for the sub-national spatial yield gradient, and calibrates the national mean yield multiplicatively to `MF1221_DM / sum(alloc_ha)` clamped to `[3.5, 12.0] t DM/ha` (`[4.5, 12.0]` fallback when `MF1221` is `NA`, e.g. `UK` 2010/2018).
5. Sets `co2_soc_t = 0`, `n_synth_applied_kg = 0`, `n2o_synth_fert_total_t = 0`, and `ghg_pasture_soil_co2e_t = 0` on all `lum_class == 99` rows, preventing any soil double-counting with cropland.

### 4.3 Carrying-Capacity Proxy ($\gamma_c$) & 2D IPF Disaggregation (`p09`)
1. **National Carrying-Capacity Proxy (`GAMMA_LEVEL = nuts0`):**
   $$\gamma_c = \frac{\sum_{i \in c} \text{forage\_dm\_t}_i}{\sum_{s} \text{LSU}_{c,s}} \quad [\text{t DM} \cdot \text{LSU}^{-1} \cdot \text{yr}^{-1}]$$
   Cell-level carrying capacity is $\text{LSU}_i = \text{forage\_dm\_t}_i / \gamma_c$, conserving `sum(LSU_i) == sum(FAOSTAT_LSU_c)` identically. Note that $\gamma_c$ is strictly a **spatial carrying-capacity proxy** rather than a physiological grass-only intake parameter: in intensive concentrate- or maize-silage-fed systems (e.g., `IT`, `BE`, `NL`), $\gamma_c$ absorbs non-grass feed imports and housed feeding.
2. **2D Iterative Proportional Fitting (`cascadecore::fienberg()`):** Disaggregates national species LSU targets (`dairy_cattle`, `non_dairy_cattle`, `sheep`, `goats`) across `(grid_id, lum_class)` rows:
   - Row marginals = pixel forage-implied $\text{LSU}_i$.
   - Column marginals = FAOSTAT national species $\text{LSU}_{c,s}$.
   - Prior seed matrix = Eurostat NUTS2 species LSU shares (`ef_lsk_bovine`, `ef_lsk_sheep`, `ef_lsk_goats` multiplied by FAOSTAT `lsu_per_head`), harmonized to NUTS 2016 (falling back to national FAOSTAT shares only where NUTS2 priors are absent).

### 4.4 Milk, Meat & Emissions Accounting (`p10`, `p11`)
- **Production (`p10`):** Ruminant meat (`meat_t`) scales directly with allocated heads (`heads * meat_t_head`). Dairy milk (`milk_t`) incorporates a Eurostat NUTS2 dairy yield index (`agr_r_milkpr / ef_lsk_bovine`, normalized to national mean `1.0`) and applies a national multiplicative `milk_shifter` to reconcile 100% with FAOSTAT `QCL` milk totals.
- **Livestock GHG (`p11`):** Per-head emission & N-flow coefficients from FAOSTAT `GLE` and `EMN` (`ch4_enteric_t`, `ch4_manure_mgt_t`, `n2o_manure_mgt_{dir,ind}_t`, `n2o_pasture_prp_{dir,ind}_t`, `n2o_manure_applied_{dir,ind}_t`, plus `n_excreted_total_kg`, `n_left_on_pasture_kg`, `n_treated_mms_kg`, `n_applied_soils_kg`).
- **Pasture Soil GHG (`p11`):**
  - `co2_soc_t = -docpd_t_c_ha_yr * area_ha * (44 / 12)`
  - Residual synthetic N on `allow_synth_nfert == TRUE` classes (`15–22`, `4012`): `nfert_synth_est_kg_ha = max(0, nfert_kg_ha - (fco_kg_c_ha / 12.0))`, avoiding double-counting organic manure N (`manure_CN_ratio_default = 12.0`), then converted to direct + indirect N2O via the same IPCC 2019 Tier 1 factors as cropland (`EF1 = 0.010`, `Frac_GASF = 0.11`, `EF4 = 0.010`, `Frac_LEACH = 0.24`, `EF5 = 0.011`).

---

## 5. Module C — Stage 17 Unified Agricultural GHG (`17_unified_agri_emissions.R`)

Stage 17 performs a full outer join of `cropland_alloc.parquet` (aggregated to `1 km` cells) and `pasture_cell_all.parquet` by `(grid_id, year)`, ensuring non-overlapping accounting boundaries:

| Source / Gas | Cropland (`main.R`) | Pasture & Livestock (`main_pasture.R`) | Unified Stage 17 (`agri_*`) |
|---|---|---|---|
| **CH4** (enteric + manure mgt.) | `0` | `pasture_ch4_total_t` | `agri_ch4_total_t` |
| **N2O** (synthetic fert. on cropland) | `cropland_n2o_total_t` | `0` (`lum 99 = 0`) | `agri_n2o_total_t` |
| **N2O** (synthetic fert. on `LUM 15–22, 4012`) | `0` | `n2o_synth_fert_total_t` | `agri_n2o_total_t` |
| **N2O** (manure mgt., PRP, applied manure) | `0` | `n2o_manure_* + n2o_pasture_prp_*` | `agri_n2o_total_t` |
| **CO2** (mineral SOC flux, `-dOCPD * 44/12`) | `cropland_co2_soc_t` | `pasture_co2_soc_t` (`lum 99 = 0`) | `agri_co2_soc_t` |

Default GWP100 follows **IPCC AR6** (`GWP_CH4 = 27`, `GWP_N2O = 273`; optional `AR5 = 28/265`, `AR4 = 25/298`), verified by signed-magnitude conservation checks (`unified_agri_emissions_manifest.json`).

---

## 6. Verification, Conservation & Empirical QA Results (`2000`, `2010`, `2018`)

All three full EU-28 Option A runs (`ibiom_2000_fodder_20261218_0346042`, `ibiom_2010_fodder_20261218_0346042`, `ibiom_2018_fodder_20261218_0346042`) passed every conservation, zero-double-counting, and external validation check (with pasture–livestock modeled across EU-26; `CY` and `MT` have no modeled pasture–livestock allocation):

### 6.1 Conservation Ledgers & Unified Totals
| Run | Cropland max `|rel_diff|` | Pasture max `|rel_diff|` | Stage 17 Status | Unified Cells | Cropland Area (Mha) | Pasture+Fodder Area (Mha) | Pasture Net GHG (Mt CO2e, AR6) |
|---|---:|---:|---|---:|---:|---:|---:|
| `ibiom_2000_fodder_20261218_0346042` | `3.67e-09` | `5.37e-13` | `PASS` | 3,138,205 | 69.43 | 81.74 | **278.95** |
| `ibiom_2010_fodder_20261218_0346042` | `4.37e-08` | `3.05e-13` | `PASS` | 3,115,047 | 66.05 | 80.25 | **245.73** |
| `ibiom_2018_fodder_20261218_0346042` | `8.05e-07` | `3.87e-13` | `PASS` | 3,107,454 | 64.42 | 81.36 | **240.33** |

### 6.2 EU-28 Per-Class Grassland & Arable Fodder Breakdown (`2018`)
| LUM Group (`ibiom_2018_fodder`) | Area (ha) | Forage DM (kt) | Mean YLDF (t DM/ha) | `co2_soc_t` | `n2o_synth_fert_total_t` | `ghg_pasture_soil_co2e_t` |
|---|---:|---:|---:|---:|---:|---:|
| `15-25_perm_grass` | 53,257,816 | 175,730.6 | 3.30 | -31,369,651 | 12,865.4 | -27,857,388 |
| `26_unmanaged` | 5,855,045 | 501.8 | 0.09 | -5,205,549 | 0.0 | -5,205,549 |
| `4012_het_int` | 1,303,271 | 3,993.4 | 3.06 | -738,331 | 501.4 | -601,456 |
| `4013_het_ext` | 900,389 | 1,231.4 | 1.37 | -688,547 | 0.0 | -688,547 |
| `99_arable_fodder` | 20,036,175 | 148,138.2 | 7.39 | **0** | **0.0** | **0.0** |

### 6.3 Independent NUTS2 & Temporal Validation
- **NUTS2 Total LSU Validation (`performance_nuts2_total_lsu.csv`, `n_nuts2 > 1`: `21–22` multi-NUTS2 countries):**
  - `2000`: median $r^2 = 0.716$, median Spearman $\rho = 0.818$
  - `2010`: median $r^2 = 0.756$, median Spearman $\rho = 0.880$
  - `2018`: median $r^2 = 0.717$, median Spearman $\rho = 0.815$
- **Prior coverage:** `IE` and `LT` achieved `100%` NUTS2 prior coverage in all three years; `HR` transitioned from `0%` in `2000` (pre-accession) to `100%` in `2010` and `2018` ($r^2 = 1.000$).

---

## 7. Known Limitations, Spatial Diagnostics & Future Work

1. **National (`NUTS0`) Carrying-Capacity Differences:** Under `GAMMA_LEVEL = nuts0`, $\gamma_c$ absorbs national differences in concentrate/silage supplementation (`2018` EU-26 range `1.52 t DM/LSU` in `PT` to `9.85 t DM/LSU` in `CZ`, excluding `CY` and `MT` where pasture–livestock is unmodeled). Under `v1.2.1`, calibrating arable fodder to Eurostat `G0000` and `MF1221` raised Italy's $\gamma_c$ from `0.63` to `4.08 t DM/LSU` (`2018`), eliminating the Northern Italy `>10 LSU/ha` stocking-density hotspots.
2. **AQUASTAT & ECIRA Irrigation Coverage:** Ten EU-28 countries (`CZ, DE, EE, FI, HR, LT, LV, PL, SE, UK`) begin AQUASTAT reporting in `2006–2010` and therefore trigger `aquastat_all_years_fallback` in `2000`; `LU` has no AQUASTAT records. In addition, the ECIRA `Total_IR_A_<year>.tif` series begins in `2010`, so `2000` uses `Total_IR_A_2010.tif`. Future work can replace `aquastat_all_years_fallback` with a constant-share back-casted panel.
3. **Coastal / Insular EPIC Edge Cases:** In `IE` (`139,270 ha`, `3.4%` of grassland) and `NL` (`2,985 ha`, `0.4%`), coastal/organic SimUs have `yldf_t_dm_ha = 0` alongside `NA` in soil/N columns, so `p07` keeps `0` yield despite `epic_imputed == TRUE`. Cyprus (`CY`) borrows nearest `EL` grassland SimUIDs, and `CY`/`MT` lack EPIC cropland SOC data.
4. **Subnational Feed Balancing:** Incorporating explicit subnational concentrate/silage trade and feed balances remains documented for future development in `docs/future_dev_subnational_feed_balance.md`.

---

## 8. Output Products, File Formats & Reproducibility

Each run directory (`<OUTPUT_DIR>/<RESULT_TAG>/`) produces:
- **1 km Verified Cloud-Optimized GeoTIFFs (`raster_res/1km/`):** `FLT4S`, `NA = -9999`, Deflate compression, internal tiling + overviews, paired with `.tif.json` 9-group metadata sidecars (`docs/output_sidecar.schema.json`), covering `cropland`, `pasture`, and `5` unified Stage 17 layers (`agri_ch4_total_t`, `agri_n2o_total_t`, `agri_co2_soc_t`, `agri_ghg_ex_soc_co2e_t`, `agri_ghg_total_co2e_t`).
- **EU Aggregated Parquets (`aggregated/`):** `<tag>_cropland_{alloc,crop_summary,irri_summary,country_diag}.parquet`, `<tag>_pasture_{cell_all,lum_all,species_alloc,country_summary,nuts2_summary,species_summary,nuts2_gamma}.parquet`, and `<tag>_agri_ghg_unified_1km.parquet`.
- **SimU & GLOBIOM Aggregations (`simu_res/`):** `<tag>_{cropland_simu_summary,cropland_globiom_lu,pasture_simu_lum,pasture_simu_total,pasture_globiom_simu}.parquet`.
- **Provenance & QA Reports:** `cropland_run_manifest.json`, `pasture_run_manifest.json`, `unified_agri_emissions_manifest.json`, `entrypoint_manifest.json`, `report/*_conservation_ledger.csv`, `report/fallbacks_log.csv`, `report/performance_*.csv`, and self-contained diagnostic figures + HTML/Markdown run reports (`report/*_run_report.{html,md}`).
