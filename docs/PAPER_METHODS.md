# Methods

## 1. Overview and Spatio-Temporal Framework

The `iBIOM-EU-AgriGrid` framework generates a spatially explicit, mass-conserving representation of European agricultural land use, crop production, irrigation, ruminant livestock distribution, and agricultural greenhouse gas (GHG) fluxes across the EU-27 and the United Kingdom (28 countries). All spatial outputs are harmonized onto a common `1 km × 1 km` reference grid in the ETRS89-extended / Lambert Azimuthal Equal Area projection (`EPSG:3035`, comprising `6,387,095` terrestrial and coastal grid cells), and are optionally aggregated onto EPIC Simulation Units (`simu_id`) and GLOBIOM-EU 5-arcminute (`~9 km`) land-use zones via exact area-weighted fractional crosswalks.

To capture structural change across European agriculture while damping inter-annual weather and reporting volatility, the framework is evaluated at three benchmark epochs: **2000** (1998–2002 mean), **2010** (2008–2012 mean), and **2018** (2016–2020 mean). The modeling system consists of three coupled components: (i) **cropland downscaling**, which allocates national crop areas, irrigated shares, crop yields, and mineral soil/fertilizer fluxes onto arable land; (ii) **pasture, arable-fodder, and ruminant livestock downscaling**, which derives forage carrying capacity and disaggregates ruminant herds, milk, and meat across grassland and temporary fodder land; and (iii) **unified agricultural GHG accounting**, which combines cropland and livestock–pasture fluxes under non-overlapping system boundaries.

### Table 1. Exogenous Input Datasets, Native Resolutions, and Harmonization Roles

| Dataset / Provider | Native Spatial Resolution | Native Temporal Coverage | Key Variables | Harmonization & Role in Pipeline |
| :--- | :--- | :--- | :--- | :--- |
| **LAMASUS / iBIOM Land Use & Management (LUM)** (`DOI: 10.5281/zenodo.21787459`) | `100 m` raster (`EPSG:3035`, `1 ha` pixel) | Snapshots: `2000`, `2010`, `2018` | Categorical land-use/management classes (`2001–2005` arable; `15–26`, `4012–4013` grassland) | Aggregated to `1 km` cells to define arable capacity ($A_i^{\text{crop}}$) and grassland class areas ($A_{i,g}^{\text{grass}}$) |
| **Unified `1 km` Spatial Spine & GLOBIOM Crosswalk** (EEA / IIASA) | `1 km` grid (`EPSG:3035`) & `5-arcmin` GLOBIOM SimU polygons | Static reference spine (NUTS 2016 boundaries) | `grid_id`, `NUTS0`, `NUTS2`, `NUTS3`, EPIC `simu_id`, fractional GLOBIOM `area_share` | Links `1 km` cells to administrative units, EPIC `simu_id` (nearest-neighbor imputation on coastal cells), and 5-arcmin GLOBIOM zones |
| **EPIC-IIASA Cropland Simulations** (IIASA) | `178,518` EU Simulation Units (`simu_id`) | Long-term climatological biophysical equilibrium | Crop yields ($y_{i,k,m}^{\text{EPIC}}$), synthetic N ($\text{FTN}$), irrigation water ($\text{IRGA}$), SOC stock ($\text{OCPD}$) & flux ($\Delta\text{OCPD}$) | Joined by `simu_id` and management tier (`M1.rf–M5.rf`, `M5.ir`); 9 non-simulated crops mapped via agronomic proxies |
| **EPIC-IIASA Grassland Simulations** (IIASA) | `352,845` EU Simulation Units (`simu_id`) | Long-term climatological biophysical equilibrium | Forage yield ($y^{\text{forage}}$), $\text{OCPD}$, $\Delta\text{OCPD}$, total N applied ($\text{NFERT}$), organic C input ($\text{FCO}$) | Joined by `(simu_id, lum_class)` across `LUM 15–26`; `4012`/`4013` mapped to Tier 3/4 proxies; missing pairs imputed via country-LUM means |
| **Storm / CAPRI Crop Priors** (JRC / EuroCARE / IIASA) | `1 km` raster (`EPSG:3035`, `26` crop bands) | Epoch-matched snapshots (`2000`, `2010`, `2018`) | Prior crop-share intensities (`p_{i,k}`) incl. fodder bands (`FARA`, `ROOF`) | Normalized per `1 km` cell as spatial priors for cropland downscaling and arable-fodder (`LUM 99`) spatial weighting |
| **FAOSTAT Agricultural Accounts** (`QCL`, `EK`, `GLE`, `EMN`) | National (`NUTS0`) | Annual; averaged over `1998–2002`, `2008–2012`, `2016–2020` | Harvested area, production, ruminant heads & LSU factors, milk/meat output, per-head $\text{CH}_4$/$\text{N}_2\text{O}$ & N excretion | Defines national conservation targets for crops, livestock heads/LSU, production, and livestock GHG/N flows |
| **FAO AQUASTAT Irrigation Statistics** | National (`NUTS0`) | Annual (`2000–2023`, country-dependent start) | Harvested irrigated temporary crop area (`1,000 ha`) | Filtered within `±5` years of each epoch (all-years fallback if absent) to construct crop-level irrigated area targets |
| **Bonn Global Map of Irrigation Areas** (Univ. Bonn) | `1 km` raster (`EPSG:3035`) | Annual (`2010–2020`; `2010` carried back to `2000`) | Irrigated area per `1 km` cell (`ha`) | Binned into decile likelihood classes to spatially allocate irrigated cropland (`M5.ir`) and cap feasible irrigated overlap |
| **Eurostat Regional, Fodder & MFA Statistics** (`ef_lsk_*`, `agr_r_milkpr`, `apro_cpsh1`, `env_ac_mfa`) | `NUTS2` (`ef_lsk_*`, `agr_r_milkpr`) & `NUTS0` (`apro_cpsh1`, `env_ac_mfa`) | Closest FSS/annual wave or 5-yr centered mean (`2000`, `2010`, `2018`) | Regional cattle/sheep/goat heads, dairy milk output, national green fodder (`G0000`) & fallow (`Q0000`) area, fodder DM extraction (`MF1221`) | Legacy NUTS codes harmonized to NUTS 2016; supplies sub-national IPF livestock priors, milk-yield indices, fallow-reserved arable fodder targets, and DM yield calibration |

---

## 2. Cropland Area, Irrigation, and Production Downscaling

### 2.1 Arable Land Capacity and Spatial Priors
For each country $c$ and benchmark epoch $t$, the total arable land capacity $A_i^{\text{crop}}$ ($\text{km}^2$) in `1 km` grid cell $i$ is obtained by summing the `100 m` LUM arable pixels across the five rainfed management intensity classes $m \in \{2001, \dots, 2005\}$ (denoted `M1.rf`–`M5.rf`):

$$A_i^{\text{crop}} = \sum_{m=1}^{5} A_{i,m}^{\text{LUM}}$$

National crop area targets $T_{c,k}^{\text{area}}$ for $K = 20$ modeled crops are derived from 5-year centered FAOSTAT `QCL` harvested area means. In the rare case where the sum of crop area targets exceeds total LUM arable capacity ($\sum_{k=1}^K T_{c,k}^{\text{area}} > \sum_{i \in c} A_i^{\text{crop}}$), targets are rescaled proportionally by $\left(\sum_{i \in c} A_i^{\text{crop}} / \sum_{k=1}^K T_{c,k}^{\text{area}}\right)(1 - 10^{-12})$ to guarantee physical feasibility.

Spatial priors $\pi_{i,k}$ for each active crop $k$ ($T_{c,k}^{\text{area}} > 0$) and the residual agricultural class (`OthAgr`, indexed $k = 0$) are extracted from the `1 km` Storm/CAPRI prior bands and normalized row-wise per cell such that $\pi_{i,0} + \sum_{k=1}^K \pi_{i,k} = 1$. If an active crop has zero prior weight across all arable cells in country $c$, a small uniform prior ($\epsilon = 10^{-6}$) is assigned prior to row normalization so that the allocation problem remains feasible.

### 2.2 Entropy-Preserving Crop Area Downscaling
Crop areas $A_{i,k}$ ($\text{km}^2$) are downscaled within each country $c$ using a bias-corrected multinomial logit / generalized cross-entropy allocation. The solver determines crop-specific scaling multipliers $\lambda_k > 0$ ($k = 1, \dots, K$) such that pixel-level crop shares take the form:

$$A_{i,k} = A_i^{\text{crop}} \cdot \frac{\lambda_k \, \pi_{i,k}}{\pi_{i,0} + \sum_{k'=1}^{K} \lambda_{k'} \, \pi_{i,k'}}$$

The multipliers $\{\lambda_k\}$ are optimized so that national harvested areas are conserved exactly for every target crop:

$$\sum_{i \in c} A_{i,k} = T_{c,k}^{\text{area}} \qquad \forall k \in \{1, \dots, K\}$$

while minimizing deviation from the Storm spatial priors, evaluated via the area-weighted Kullback–Leibler divergence $D_{\text{KL}}$ between posterior and prior crop distributions. Residual cropland area in each cell ($A_{i,0} = A_i^{\text{crop}} - \sum_{k=1}^K A_{i,k} \ge 0$, `OthAgr`) emerges endogenously from the remaining cell capacity and is subsequently available for arable-fodder carrying capacity in Section 3.2. Within each cell, allocated crop area $A_{i,k}$ inherits the cell's native `M1.rf`–`M5.rf` management shares proportionally.

### 2.3 Binned-Likelihood Irrigation Allocation
National crop-level irrigated area targets $T_{c,k}^{\text{irri}}$ ($\text{km}^2$) are constructed from FAO AQUASTAT (`Harvested irrigated temporary crop area`) using observations within a $\pm 5$-year window centered on each epoch $t$ (falling back to all available reporting years only when a country lacks positive records inside the $\pm 5$-year window). Nine crops with dedicated AQUASTAT entries (`Wheat`, `Barley`, `Maize`, `Rice`, `Potatoes`, `Sugar beet`, `Sunflower`, `Soybeans`, `Cotton`) are mapped directly; remaining crops draw from AQUASTAT aggregate buckets (`Other cereals`, `Leguminous crops`, `Other crops`) partitioned in proportion to $T_{c,k}^{\text{area}}$ among uncovered crops within each bucket. To prevent reporting artifacts from exceeding physical crop extent, each target is bounded by $T_{c,k}^{\text{irri}} \le 0.8 \, T_{c,k}^{\text{area}}$.

Spatially, the `1 km` Bonn irrigated area raster ($\text{irri}_i^{\text{Bonn}} \in [0, 100]\,\text{ha}$) is extracted at cell centroids (using the exact epoch raster for `2010` and `2018`, and carrying `2010` back for `2000`). Each cell is partitioned into ordered decile-likelihood shares:

$$s_{i,b} = \begin{cases} \text{irri}_i^{\text{Bonn}} / 100, & \text{if } b = \min\!\left(\lceil \min(\text{irri}_i^{\text{Bonn}}, 100) / 10 \rceil,\, 10\right) \\ 0, & \text{for all other } b \in \{10, \dots, 1\} \end{cases}, \qquad s_{i,\text{rest}} = \max\!\left(0,\, 1 - \sum_{b=1}^{10} s_{i,b}\right)$$

For each crop $k$, irrigated area $A_{i,k}^{\text{irri}}$ (assigned to management class `M5.ir`) is allocated greedily from the highest likelihood bin ($b = 10$) down to $b = 1$ (and $b = \text{rest}$ where needed). At step $b$, available capacity $W_{k,b} = \sum_{i \in c} A_{i,k} s_{i,b}$ either fills completely if remaining target $R_{k,b} \ge W_{k,b}$ or is scaled proportionally by $R_{k,b} / W_{k,b}$. Total allocated irrigation for crop $k$ is therefore bounded by the spatial overlap ceiling $\min\!\left(T_{c,k}^{\text{irri}}, \sum_{i \in c} A_{i,k}\,\mathbb{I}[\text{irri}_i^{\text{Bonn}} > 0]\right)$, and rainfed area is reduced identically ($A_{i,k}^{\text{rf}} = A_{i,k} - A_{i,k}^{\text{irri}}$).

### 2.4 Production Reconciliation and Cropland GHG Accounting
Cell-level crop yields $y_{i,k,m}^{\text{EPIC}}$ ($\text{t}\,\text{ha}^{-1}$) and environmental externalities ($\text{FTN}$, $\text{IRGA}$, $\text{OCPD}$, $\Delta\text{OCPD}$) are joined from EPIC-IIASA cropland tables by `(simu_id, crop_code, mgmt_class)`, mapping nine non-simulated crops to biophysical proxies (`Srgh, Mill, SugC` $\to$ `Corn`; `BeaD, ChkP, Gnut` $\to$ `Soya`; `Cott` $\to$ `Sunf`; `Cass, SwPo` $\to$ `Pota`). National production is reconciled exactly to FAOSTAT `QCL` targets $P_{c,k}^{\text{FAO}}$ via a multiplicative crop-specific yield shifter $\alpha_{c,k}$:

$$\alpha_{c,k} = \frac{P_{c,k}^{\text{FAO}}}{\sum_{i \in c} \sum_{m} \left(100 \, A_{i,k,m}\right) \, y_{i,k,m}^{\text{EPIC}}}, \qquad \tilde{y}_{i,k,m} = \alpha_{c,k} \, y_{i,k,m}^{\text{EPIC}}$$

Cropland GHG emissions are computed on all active target-crop allocations ($k \neq 0$) following IPCC (2019) Tier 1 methodology. Mineral soil organic carbon (SOC) $\text{CO}_2$ flux ($\text{t}\,\text{CO}_2\,\text{yr}^{-1}$, negative denoting net soil carbon sequestration) and direct plus indirect synthetic fertilizer $\text{N}_2\text{O}$ emissions ($\text{t}\,\text{N}_2\text{O}\,\text{yr}^{-1}$) are given by:

$$\text{CO}_{2,i,k,m}^{\text{SOC}} = -\Delta\text{OCPD}_{i,k,m} \cdot A_{i,k,m}^{\text{ha}} \cdot \frac{44}{12}$$

$$N_{i,k,m}^{\text{synth}} = \text{FTN}_{i,k,m} \cdot A_{i,k,m}^{\text{ha}}, \qquad \text{N}_2\text{O}_{i,k,m}^{\text{dir}} = \frac{N_{i,k,m}^{\text{synth}}}{1000} \cdot \text{EF}_1 \cdot \frac{44}{28}$$

$$\text{N}_2\text{O}_{i,k,m}^{\text{ind}} = \frac{N_{i,k,m}^{\text{synth}}}{1000} \cdot \left(\text{Frac}_{\text{GASF}} \cdot \text{EF}_4 + \text{Frac}_{\text{LEACH}} \cdot \text{EF}_5\right) \cdot \frac{44}{28}$$

using IPCC (2019) default parameters: $\text{EF}_1 = 0.010\,\text{kg}\,\text{N}_2\text{O-N}\,(\text{kg}\,\text{N})^{-1}$, $\text{Frac}_{\text{GASF}} = 0.11$, $\text{EF}_4 = 0.010$, $\text{Frac}_{\text{LEACH}} = 0.24$, and $\text{EF}_5 = 0.011$.

---

## 3. Grassland, Arable Fodder, and Ruminant Livestock Downscaling

### 3.1 Grassland Taxonomy and Biophysical Parameterization
Permanent and semi-natural grassland areas $A_{i,g}^{\text{grass}}$ ($\text{ha}$) are aggregated from `100 m` LUM pixels across `14` grassland classes: managed pastures (`15–18`, very high to low intensity), mown grasslands (`19–22`), rough grazing (`23`), silvopastoral agroforestry (`24`), managed semi-natural grassland (`25`), unmanaged semi-natural grassland (`26`), and intensive/extensive heterogeneous agricultural-grassland mosaics (`4012` C1 and `4013` C2). Leftover non-agricultural grassland (`40000`) is excluded.

EPIC grassland tables provide `simu_id`-specific forage yields ($y^{\text{forage}}$, $\text{t}\,\text{DM}\,\text{ha}^{-1}$), SOC fluxes ($\Delta\text{OCPD}$), total N inputs ($\text{NFERT}$), and organic manure carbon inputs ($\text{FCO}$) natively for `LUM 15–26` across five intensity tiers (medians `4.79`, `3.70`, `2.55`, `1.31`, and `0.07` $\text{t}\,\text{DM}\,\text{ha}^{-1}$). Because heterogeneous mosaic classes `4012` and `4013` are not natively simulated in EPIC, `4012` (intensive C1) is parameterized using EPIC Tier 3 moderate pasture (`LUM 17`, synthetic N permitted) and `4013` (extensive C2) is parameterized using EPIC Tier 4 extensive pasture (`LUM 18`, with synthetic N fixed to zero), while `LUM 26` retains its native unmanaged EPIC parameterization.

### 3.2 Arable Fodder Carrying Capacity
Permanent grassland forage supply is supplemented by temporary arable fodder (`LUM 99`) derived from cropland `OthAgr` area ($A_{i,0}$), constrained per `1 km` cell by remaining non-pasture land capacity, $A_{i,99}^{\text{cap}} = \min\!\left(100 A_{i,0},\, \max\!\left(0,\, 100 - \sum_{g \neq 99} A_{i,g}^{\text{grass}}\right)\right)$ ($\text{ha}$). Within each country $c$, the national arable-fodder area target $T_{c,99}^{\text{area}}$ is anchored to Eurostat `apro_cpsh1` green fodder area (`G0000`, 5-year centered means with `2000` duplication fallbacks replaced by nearest reliable observations), bounded by available unassigned cropland after reserving Eurostat fallow land (`Q0000`):

$$T_{c,99}^{\text{area}} = \min\!\left(A_{c,\text{G0000}}^{\text{Eurostat}},\, \max\!\left(0,\, \sum_{i \in c} A_{i,99}^{\text{cap}} - A_{c,\text{Q0000}}^{\text{Eurostat}}\right)\right)$$

To distribute $T_{c,99}^{\text{area}}$ across cells without suppressing Mediterranean systems via permanent crops, Storm/CAPRI relative fodder weights are computed exclusively over arable residual classes $\mathcal{U}_{\text{arb}} = \{\text{INDU}, \text{TOBA}, \text{VEGE}\}$:

$$w_i^{\text{fod}} = \frac{p_{i,\text{FARA}} + p_{i,\text{ROOF}}}{p_{i,\text{FARA}} + p_{i,\text{ROOF}} + \sum_{u \in \mathcal{U}_{\text{arb}}} p_{i,u}}, \qquad \tilde{w}_i^{\text{fod}} = \max\!\left(w_i^{\text{fod}},\, 10^{-3}\right)$$

Cell areas $A_{i,99} \le A_{i,99}^{\text{cap}}$ are allocated via capacity-constrained water-filling proportional to $\tilde{w}_i^{\text{fod}} A_{i,99}^{\text{cap}}$ until $\sum_{i \in c} A_{i,99} = T_{c,99}^{\text{area}}$. Sub-national yield gradients follow EPIC mown-grass yields ($y_{i,99}^{\text{EPIC}}$, `LUM 19–22` matched to cropland intensity `M5` $\to$ `19`, `M4` $\to$ `20`, `M3` $\to$ `21`, `M1–M2` $\to$ `22`), while the national mean fodder yield is calibrated to Eurostat EW-MFA fodder extraction ($\text{MF1221}^{\text{DM}} = 0.85 \times \text{MF1221}$) within an agronomic envelope $[3.5, 12.0]\,\text{t}\,\text{DM}\,\text{ha}^{-1}$ (or $[4.5, 12.0]$ where $\text{MF1221}$ is unreported):

$$\bar{y}_{c,99}^{\text{tgt}} = \min\!\left(12.0,\, \max\!\left(3.5,\, \frac{\text{MF1221}_c^{\text{DM}}}{T_{c,99}^{\text{area}}}\right)\right), \qquad F_{i,99} = A_{i,99} \, y_{i,99}^{\text{EPIC}} \cdot \frac{\bar{y}_{c,99}^{\text{tgt}}}{\bar{y}_{c,99}^{\text{EPIC}}}$$

To strictly avoid double-counting soil fluxes already represented on cropland, all pasture-side SOC and synthetic fertilizer $\text{N}_2\text{O}$ fluxes on `LUM 99` are fixed to zero.

### 3.3 Carrying-Capacity Proxy and 2D Iterative Proportional Fitting
Total forage dry matter in cell–class $(i,g)$ is $F_{i,g} = A_{i,g} \, y_{i,g}^{\text{forage}}$ ($\text{t}\,\text{DM}\,\text{yr}^{-1}$). Under the default national calibration, a country-specific carrying-capacity coefficient $\gamma_c$ ($\text{t}\,\text{DM}\,\text{LSU}^{-1}\,\text{yr}^{-1}$) links total domestic forage supply to total FAOSTAT ruminant livestock units ($L_{c,s}^{\text{FAO}}$, using harmonized `EK` LSU weights: `0.90` for EU-15 cattle, `0.60` for Eastern EU and Malta cattle, `0.10` for sheep and goats):

$$\gamma_c = \frac{\sum_{i \in c} \sum_{g} F_{i,g}}{\sum_{s \in \mathcal{S}} L_{c,s}^{\text{FAO}}}, \qquad L_{i,g} = \frac{F_{i,g}}{\gamma_c}$$

where $\mathcal{S} = \{\text{dairy\_cattle}, \text{non\_dairy\_cattle}, \text{sheep}, \text{goats}\}$. Rather than representing pure physiological grass intake, $\gamma_c$ acts as an endogenous spatial carrying-capacity proxy that absorbs national differences in concentrate supplementation, maize silage, and housed feeding. (An optional sub-national `NUTS2` variant computes regional $\gamma_r$ clamped within $[0.25, 4.0]\,\gamma_c$ and renormalized to preserve $\sum_{i \in c} L_{i,g} = \sum_s L_{c,s}^{\text{FAO}}$.)

Species-level livestock units $L_{i,g,s}$ are disaggregated via two-dimensional Iterative Proportional Fitting (IPF; Fienberg/Sinkhorn–Knopp algorithm) minimizing the Kullback–Leibler divergence from a Eurostat `NUTS2` prior seed matrix $P_{i,g,s}^{(0)} = L_{i,g} \, \pi_{r(i),s}^{\text{FSS}}$:

$$\min_{L_{i,g,s} \ge 0} \sum_{i,g,s} L_{i,g,s} \ln\!\left(\frac{L_{i,g,s}}{P_{i,g,s}^{(0)}}\right) \quad \text{subject to} \quad \sum_{s \in \mathcal{S}} L_{i,g,s} = L_{i,g} \;\;\forall (i,g), \qquad \sum_{i \in c, g} L_{i,g,s} = L_{c,s}^{\text{FAO}} \;\;\forall s \in \mathcal{S}$$

Here $\pi_{r(i),s}^{\text{FSS}}$ denotes the `NUTS2` species LSU share derived from Eurostat Farm Structure Survey (`ef_lsk_bovine`, `ef_lsk_sheep`, `ef_lsk_goats`) harmonized to NUTS 2016 boundaries (falling back to national FAOSTAT shares where `NUTS2` priors are unavailable).

### 3.4 Milk and Ruminant Meat Reconciliation
Allocated animal heads $H_{i,g,s} = L_{i,g,s} / \text{lsu\_per\_head}_{c,s}$ drive meat production proportionally to national FAOSTAT slaughter ratios ($\text{meat}_{i,g,s} = H_{i,g,s} \cdot \text{meat\_per\_head}_{c,s}$). For dairy cattle, spatial heterogeneity in milk productivity is incorporated via a `NUTS2` dairy yield index $I_{r(i)}^{\text{milk}} = y_{r(i)}^{\text{FSS}} / \bar{y}_c^{\text{FSS}}$ computed from Eurostat `agr_r_milkpr` divided by `ef_lsk_bovine` dairy cows (normalized to a national head-weighted mean of `1.0`), followed by a multiplicative national reconciliation factor ensuring exact agreement with FAOSTAT `QCL` national milk totals.

---

## 4. Livestock, Pasture Soil, and Unified Agricultural GHG Accounting

Livestock non-$\text{CO}_2$ emissions ($\text{CH}_4$ from enteric fermentation and manure management; $\text{N}_2\text{O}$ from manure management, pasture/range/paddock deposition, and manure applied to soils) and nitrogen flows (excreted, left on pasture, treated in manure management systems, and applied to soils) are computed directly from allocated heads $H_{i,g,s}$ using country- and epoch-specific FAOSTAT `GLE` and `EMN` per-head coefficients.

At the land-unit level ($g \neq 99$), pasture mineral SOC $\text{CO}_2$ flux is computed identically to cropland ($\text{CO}_{2,i,g}^{\text{SOC}} = -\Delta\text{OCPD}_{i,g} \cdot A_{i,g} \cdot \frac{44}{12}$). To isolate synthetic mineral fertilizer $\text{N}_2\text{O}$ without double-counting organic manure N already accounted for in livestock manure pathways, EPIC total applied N ($\text{NFERT}_{i,g}$) is decomposed by subtracting estimated organic manure N using a standard manure C:N ratio of `12:1`:

$$N_{i,g}^{\text{synth}} = \max\!\left(0,\, \text{NFERT}_{i,g} - \frac{\text{FCO}_{i,g}}{12}\right) \cdot A_{i,g} \cdot \mathbb{I}[g \in \{15\text{–}22, 4012\}]$$

Direct and indirect synthetic $\text{N}_2\text{O}$ emissions are then evaluated from $N_{i,g}^{\text{synth}}$ using the same IPCC (2019) Tier 1 emission factors ($\text{EF}_1, \text{Frac}_{\text{GASF}}, \text{EF}_4, \text{Frac}_{\text{LEACH}}, \text{EF}_5$) as cropland.

Finally, `1 km` cropland and pasture–livestock layers are combined via a full outer join on `(grid_id, year)`. Total agricultural GHG emissions ($\text{t}\,\text{CO}_2\text{e}\,\text{yr}^{-1}$) in cell $i$ under IPCC AR6 100-year Global Warming Potentials ($\text{GWP}_{\text{CH}_4} = 27$, $\text{GWP}_{\text{N}_2\text{O}} = 273$; AR5 and AR4 also supported) are:

$$\text{GHG}_i^{\text{agri}} = \underbrace{\left(\text{CO}_{2,i}^{\text{SOC,crop}} + \text{CO}_{2,i}^{\text{SOC,past}}\right)}_{\text{net mineral SOC }\text{CO}_2} + \text{GWP}_{\text{CH}_4}\left(\text{CH}_{4,i}^{\text{ent}} + \text{CH}_{4,i}^{\text{mms}}\right) + \text{GWP}_{\text{N}_2\text{O}}\left(\text{N}_2\text{O}_i^{\text{crop}} + \text{N}_2\text{O}_i^{\text{past,synth}} + \text{N}_2\text{O}_i^{\text{livestock}}\right)$$

System boundaries are strictly partitioned: cropland accounts for arable synthetic N and cropland SOC; pasture accounts for grassland synthetic N and grassland SOC (excluding `LUM 99`); and livestock accounts for enteric $\text{CH}_4$, manure management, and manure N applied to soils.

---

## 5. Validation, Conservation Performance, and Methodological Caveats

Across all three benchmark epochs (`2000`, `2010`, `2018`), national area, production, livestock, and GHG accounts are conserved to machine/solver precision (maximum relative deviation $\le 8.05 \times 10^{-7}$ for cropland targets and $\le 5.36 \times 10^{-13}$ for pasture–livestock targets). Independent evaluation of modeled `NUTS2` total LSU against Eurostat `ef_lsk_*` observations across `21–22` multi-region countries yields a median $r^2 = 0.772$ (Spearman $\rho = 0.818$) in `2000`, $r^2 = 0.760$ ($\rho = 0.860$) in `2010`, and $r^2 = 0.753$ ($\rho = 0.820$) in `2018`. Under AR6, EU-26 net pasture–livestock GHG totals decline from `278.95 Mt CO2e` (`2000`) to `245.73 Mt CO2e` (`2010`) and `240.33 Mt CO2e` (`2018`).

Four structural caveats should be noted when interpreting the outputs:
1. **National Carrying-Capacity Calibration:** Because default $\gamma_c$ is calibrated at `NUTS0`, national differences in concentrate-fed and housed livestock intensity remain absorbed into $\gamma_c$ (`2018` EU-26 range: `1.85–9.85 t DM LSU⁻¹`), which can create step changes across international borders even though biophysical forage yields and SOC remain smooth.
3. **AQUASTAT and Bonn Irrigation Temporal Coverage:** Ten EU member states (`CZ`, `DE`, `EE`, `FI`, `HR`, `LT`, `LV`, `PL`, `SE`, `UK`) begin reporting crop-level AQUASTAT irrigation between `2006` and `2010` (triggering an all-years fallback in `2000`), Luxembourg lacks AQUASTAT records, and the Bonn `Total_IR_A` raster series begins in `2010` (requiring `2010` carry-back for `2000`).
4. **Coastal and Insular EPIC Imputations:** In Ireland (`3.4%` of grassland area) and the Netherlands (`0.4%`), small coastal/organic SimUs carry zero EPIC forage yield alongside missing soil/N entries; Cyprus (`CY`) borrows nearest Greek grassland SimUs and both `CY` and `MT` lack EPIC cropland SOC data.
5. **Sub-National Feed Trade:** Explicit sub-national modeling of concentrate imports and inter-regional silage trade is outside the current `v1.1` scope and remains a priority for future development.
