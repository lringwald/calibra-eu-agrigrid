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

> **Working draft (`v1.2.1`, commit `0346042`):** Summary and validation values are sourced from the `20261218_0346042` runs; inline registry macros and formal bibliography keys are pending final manuscript build integration.

# Methods

## 1. Overview and Spatio-Temporal Framework

The CALIBRA-EU-AgriGrid framework produces a spatially explicit, mass-conserving representation of European agricultural land use, crop production, irrigation, ruminant livestock distribution, and agricultural greenhouse gas (GHG) fluxes across the EU-27 and the United Kingdom (28 countries). All spatial outputs are harmonized onto a common 1 km × 1 km reference grid in the ETRS89-extended / Lambert Azimuthal Equal Area projection (EPSG:3035, comprising 6,387,095 terrestrial and coastal grid cells).

To capture structural change across European agriculture while damping inter-annual weather and reporting volatility, the framework is evaluated at three benchmark epochs: **2000** (1998–2002 mean), **2010** (2008–2012 mean), and **2018** (2016–2020 mean). The modeling system consists of three coupled components: (i) **cropland downscaling**, which allocates national crop areas, irrigated shares, crop yields, and mineral soil and fertilizer fluxes onto arable land; (ii) **grassland, arable-fodder, and ruminant livestock downscaling**, which derives forage carrying capacity and disaggregates ruminant herds, milk, and meat across grassland and temporary fodder land; and (iii) **unified agricultural GHG accounting**, which combines cropland and livestock–pasture fluxes under non-overlapping system boundaries.

### Table 1. Input Datasets, Native Resolutions, and Roles in the Framework

| Dataset / Provider | Native Spatial Resolution | Native Temporal Coverage | Key Variables | Harmonization and Role |
| :--- | :--- | :--- | :--- | :--- |
| **LAMASUS / iBIOM Land Use & Management (LUM)** (DOI: `10.5281/zenodo.21787459`) | 100 m raster (EPSG:3035, 1 ha pixel) | Snapshots: 2000, 2010, 2018 | Categorical arable management intensity tiers and grassland classes | Aggregated to 1 km cells to define arable capacity ($A_i^{\text{crop}}$) and grassland class areas ($A_{i,g}^{\text{grass}}$) |
| **European 1 km Reference Grid** (EEA / IIASA) | 1 km grid (EPSG:3035) | Static reference grid (NUTS 2016 boundaries) | Cell coordinates, NUTS0/NUTS2/NUTS3 administrative units, and biophysical simulation unit links | Links 1 km cells to administrative regions and EPIC biophysical simulation units (nearest-neighbor assignment on coastal cells) |
| **EPIC-IIASA Cropland Simulations** (IIASA) | 178,518 EU simulation units | Long-term climatological equilibrium | Crop yields ($y_{i,k,m}^{\text{EPIC}}$), synthetic N fertilizer, irrigation water requirement, SOC stock and annual SOC flux ($\Delta\text{SOC}$) | Matched by simulation unit, crop, and management tier (five rainfed tiers and irrigated high-input); nine non-simulated crops mapped via agronomic proxies |
| **EPIC-IIASA Grassland Simulations** (IIASA) | 352,845 EU simulation units | Long-term climatological equilibrium | Forage yield ($y^{\text{forage}}$), SOC stock and annual flux ($\Delta\text{SOC}$), total applied N, and organic manure C input | Matched by simulation unit and grassland management class across five intensity tiers; heterogeneous mosaics mapped to moderate/extensive pasture proxies; missing cells imputed via country-class means |
| **EU Probabilistic Crop-Share Priors** (Baumert et al., 2025; Univ. of Bonn; DOI: `10.1016/j.dib.2025.111472`, Zenodo `10.5281/zenodo.14409497`) | 1 km raster (EPSG:3035, 25 crop classes) | Annual (1990–2018; matched to 2000, 2010, 2018) | Expected crop-share intensities ($p_{i,k}$), including arable fodder and root fodder crops | Normalized per 1 km cell as spatial priors for cropland downscaling and temporary arable-fodder allocation |
| **FAOSTAT Agricultural Accounts** (FAO) | National (NUTS0) | Annual; averaged over 1998–2002, 2008–2012, 2016–2020 | Harvested area, crop production, ruminant heads and livestock unit (LSU) weights, milk and meat output, per-head $\text{CH}_4$/$\text{N}_2\text{O}$ and N excretion | Defines national conservation targets for crops, livestock herds, production, and livestock GHG and N flows |
| **FAO AQUASTAT Irrigation Statistics** (FAO) | National (NUTS0) | Annual (2000–2023, country-dependent start) | Harvested irrigated temporary crop area | Averaged within $\pm 5$ years of each epoch (all-years fallback where absent) to construct crop-level irrigated area targets |
| **ECIRA Total Irrigated Area** (Zhu et al., 2025; DOI: `10.1038/s41597-025-05628-y`, Zenodo `10.5281/zenodo.13836971`) | 1 km raster (EPSG:3035) | Annual (2010–2020; 2010 carried back to 2000) | Total irrigated area per 1 km cell (ha) | Binned into decile likelihood classes to spatially allocate irrigated cropland and cap feasible irrigated overlap |
| **Eurostat Regional, Fodder, and Material Flow Statistics** (Eurostat) | NUTS2 (livestock and milk) and NUTS0 (fodder, fallow, material flows) | Closest Farm Structure Survey / annual wave or 5-year centered mean | Regional cattle, sheep, and goat heads; dairy milk output; national green fodder and fallow areas; fodder dry-matter extraction | Legacy NUTS codes harmonized to NUTS 2016; supplies sub-national livestock priors, dairy yield indices, fallow-reserved arable fodder targets, and dry-matter yield calibration |

---

## 2. Cropland Area, Irrigation, and Production Downscaling

### 2.1 Arable Land Capacity and Spatial Priors
For each country $c$ and benchmark epoch $t$, the total arable land capacity $A_i^{\text{crop}}$ ($\text{km}^2$) in 1 km grid cell $i$ is obtained by summing the 100 m LUM arable pixels across the five rainfed management intensity tiers ($m \in \{1, \dots, 5\}$, ranging from very low to very high input):

$$A_i^{\text{crop}} = \sum_{m=1}^{5} A_{i,m}^{\text{LUM}}$$

National crop area targets $T_{c,k}^{\text{area}}$ for $K = 20$ modeled crops are derived from 5-year centered FAOSTAT harvested area means. In the rare case where the sum of national crop targets exceeds total LUM arable capacity ($\sum_{k=1}^K T_{c,k}^{\text{area}} > \sum_{i \in c} A_i^{\text{crop}}$), targets are rescaled proportionally to match available arable land so that the allocation remains physically feasible.

Spatial priors $\pi_{i,k}$ for each active crop $k$ ($T_{c,k}^{\text{area}} > 0$) and the residual agricultural class (indexed $k = 0$) are extracted from the 1 km EU probabilistic expected crop-share maps (Baumert et al., 2025; methodology in Baumert et al., 2024) and normalized row-wise per cell such that $\pi_{i,0} + \sum_{k=1}^K \pi_{i,k} = 1$. If an active crop has zero prior weight across all arable cells in country $c$, a small uniform prior ($\epsilon = 10^{-6}$) is assigned before normalization to preserve feasibility.

### 2.2 Entropy-Preserving Crop Area Downscaling
Crop areas $A_{i,k}$ ($\text{km}^2$) are downscaled within each country $c$ using a bias-corrected multinomial logit / generalized cross-entropy allocation. The solver determines crop-specific scaling multipliers $\lambda_k > 0$ ($k = 1, \dots, K$) such that cell-level crop shares take the form:

$$A_{i,k} = A_i^{\text{crop}} \cdot \frac{\lambda_k \, \pi_{i,k}}{\pi_{i,0} + \sum_{k'=1}^{K} \lambda_{k'} \, \pi_{i,k'}}$$

The multipliers $\{\lambda_k\}$ are optimized so that national harvested areas are conserved exactly for every target crop:

$$\sum_{i \in c} A_{i,k} = T_{c,k}^{\text{area}} \qquad \forall k \in \{1, \dots, K\}$$

while minimizing deviation from the Baumert et al. (2025) expected crop-share priors, measured by the area-weighted Kullback–Leibler divergence $D_{\text{KL}}$ between posterior and prior crop distributions. Residual cropland area in each cell ($A_{i,0} = A_i^{\text{crop}} - \sum_{k=1}^K A_{i,k} \ge 0$) emerges endogenously from the remaining cell capacity and is subsequently available for temporary arable-fodder carrying capacity (Section 3.2). Within each cell, allocated crop area $A_{i,k}$ inherits the cell's native rainfed management intensity shares proportionally.

### 2.3 Binned-Likelihood Irrigation Allocation
National crop-level irrigated area targets $T_{c,k}^{\text{irri}}$ ($\text{km}^2$) are constructed from FAO AQUASTAT harvested irrigated temporary crop area using observations within a $\pm 5$-year window centered on each epoch $t$ (falling back to all available reporting years only when a country lacks positive records inside the $\pm 5$-year window). Nine crops with dedicated AQUASTAT entries (wheat, barley, maize, rice, potatoes, sugar beet, sunflower, soybeans, and cotton) are mapped directly; remaining crops draw from AQUASTAT aggregate categories (other cereals, leguminous crops, and other crops) partitioned in proportion to $T_{c,k}^{\text{area}}$ among uncovered crops within each category. To prevent reporting artifacts from exceeding physical crop extent, each irrigated target is bounded by $T_{c,k}^{\text{irri}} \le 0.8 \, T_{c,k}^{\text{area}}$.

Spatially, the 1 km ECIRA total irrigated area raster ($\text{irri}_i^{\text{ECIRA}} \in [0, 100]\,\text{ha}$; Zhu et al., 2025) is sampled at cell centroids (using the exact epoch raster for 2010 and 2018, and carrying 2010 back for 2000). Each cell is partitioned into ordered decile-likelihood shares:

$$s_{i,b} = \begin{cases} \text{irri}_i^{\text{ECIRA}} / 100, & \text{if } b = \min\!\left(\lceil \min(\text{irri}_i^{\text{ECIRA}}, 100) / 10 \rceil,\, 10\right) \\ 0, & \text{for all other } b \in \{10, \dots, 1\} \end{cases}, \qquad s_{i,\text{rest}} = \max\!\left(0,\, 1 - \sum_{b=1}^{10} s_{i,b}\right)$$

For each crop $k$, irrigated area $A_{i,k}^{\text{irri}}$ (assigned to irrigated high-input management) is allocated sequentially from the highest likelihood bin ($b = 10$) down to $b = 1$ (and $b = \text{rest}$ where needed). At step $b$, available capacity $W_{k,b} = \sum_{i \in c} A_{i,k} s_{i,b}$ either fills completely if remaining target $R_{k,b} \ge W_{k,b}$ or is scaled proportionally by $R_{k,b} / W_{k,b}$. Total allocated irrigation for crop $k$ is therefore bounded by the spatial overlap ceiling $\min\!\left(T_{c,k}^{\text{irri}}, \sum_{i \in c} A_{i,k}\,\mathbb{I}[\text{irri}_i^{\text{ECIRA}} > 0]\right)$, and rainfed area is reduced identically ($A_{i,k}^{\text{rf}} = A_{i,k} - A_{i,k}^{\text{irri}}$).

### 2.4 Production Reconciliation and Cropland GHG Accounting
Cell-level crop yields $y_{i,k,m}^{\text{EPIC}}$ ($\text{t}\,\text{ha}^{-1}$) and environmental externalities (synthetic N fertilizer rate $N_{i,k,m}^{\text{rate}}$, irrigation water requirement, soil organic carbon stock, and annual mineral SOC change $\Delta\text{SOC}_{i,k,m}$) are matched from EPIC-IIASA cropland simulations by simulation unit, crop, and management tier. Nine minor crops not natively simulated in EPIC are mapped to agronomic proxies (sorghum, millet, and sugar cane to maize; dry beans, chickpeas, and groundnuts to soybean; cotton to sunflower; cassava and sweet potato to potato). National production is reconciled exactly to FAOSTAT targets $P_{c,k}^{\text{FAO}}$ via a multiplicative crop-specific yield shifter $\alpha_{c,k}$:

$$\alpha_{c,k} = \frac{P_{c,k}^{\text{FAO}}}{\sum_{i \in c} \sum_{m} \left(100 \, A_{i,k,m}\right) \, y_{i,k,m}^{\text{EPIC}}}, \qquad \tilde{y}_{i,k,m} = \alpha_{c,k} \, y_{i,k,m}^{\text{EPIC}}$$

Cropland GHG emissions are computed across all active modeled crops ($k \neq 0$) following IPCC (2019) Tier 1 methodology. Mineral soil organic carbon (SOC) $\text{CO}_2$ flux ($\text{t}\,\text{CO}_2\,\text{yr}^{-1}$, negative denoting net soil carbon sequestration) and direct plus indirect synthetic fertilizer $\text{N}_2\text{O}$ emissions ($\text{t}\,\text{N}_2\text{O}\,\text{yr}^{-1}$) are given by:

$$\text{CO}_{2,i,k,m}^{\text{SOC}} = -\Delta\text{SOC}_{i,k,m} \cdot A_{i,k,m}^{\text{ha}} \cdot \frac{44}{12}$$

$$N_{i,k,m}^{\text{synth}} = N_{i,k,m}^{\text{rate}} \cdot A_{i,k,m}^{\text{ha}}, \qquad \text{N}_2\text{O}_{i,k,m}^{\text{dir}} = \frac{N_{i,k,m}^{\text{synth}}}{1000} \cdot \text{EF}_1 \cdot \frac{44}{28}$$

$$\text{N}_2\text{O}_{i,k,m}^{\text{ind}} = \frac{N_{i,k,m}^{\text{synth}}}{1000} \cdot \left(\text{Frac}_{\text{GASF}} \cdot \text{EF}_4 + \text{Frac}_{\text{LEACH}} \cdot \text{EF}_5\right) \cdot \frac{44}{28}$$

using IPCC (2019) default parameters: $\text{EF}_1 = 0.010\,\text{kg}\,\text{N}_2\text{O-N}\,(\text{kg}\,\text{N})^{-1}$, $\text{Frac}_{\text{GASF}} = 0.11$, $\text{EF}_4 = 0.010$, $\text{Frac}_{\text{LEACH}} = 0.24$, and $\text{EF}_5 = 0.011$.

---

## 3. Grassland, Arable Fodder, and Ruminant Livestock Downscaling

### 3.1 Grassland Taxonomy and Biophysical Parameterization
Permanent and semi-natural grassland areas $A_{i,g}^{\text{grass}}$ ($\text{ha}$) are aggregated from 100 m LUM pixels across 14 agricultural grassland classes: managed pastures across four intensity levels (very high to low), mown grasslands across four intensity levels, rough grazing, silvopastoral agroforestry, managed semi-natural grassland, unmanaged semi-natural grassland, and intensive and extensive heterogeneous agricultural-grassland mosaics. Non-agricultural leftover grassland is excluded.

EPIC-IIASA grassland simulations provide simulation-unit-specific forage yields ($y^{\text{forage}}$, $\text{t}\,\text{DM}\,\text{ha}^{-1}$), annual mineral SOC fluxes ($\Delta\text{SOC}$), total applied N ($N^{\text{tot}}$), and organic manure carbon inputs ($C^{\text{org}}$) natively across the 12 core grassland classes organized into five biophysical intensity tiers (EU medians: 4.79, 3.70, 2.55, 1.31, and 0.07 $\text{t}\,\text{DM}\,\text{ha}^{-1}$). Because heterogeneous agricultural-grassland mosaics are not natively simulated in EPIC, intensive mosaics are parameterized using moderate managed pasture (Tier 3, synthetic N permitted) and extensive mosaics are parameterized using low-intensity pasture (Tier 4, synthetic N fixed to zero), while unmanaged semi-natural grassland retains its native unmanaged EPIC parameterization.

### 3.2 Arable Fodder Carrying Capacity
Permanent grassland forage supply is supplemented by temporary arable fodder (denoted class $f$) derived from residual cropland ($A_{i,0}$), constrained per 1 km cell by remaining non-pasture land capacity, $A_{i,f}^{\text{cap}} = \min\!\left(100 A_{i,0},\, \max\!\left(0,\, 100 - \sum_{g \neq f} A_{i,g}^{\text{grass}}\right)\right)$ ($\text{ha}$). Within each country $c$, the national arable-fodder area target $T_{c,f}^{\text{area}}$ is anchored to Eurostat national green-fodder statistics (5-year centered means, replacing known 2000 reporting duplications with the nearest reliable epoch), bounded by available unassigned cropland after reserving Eurostat fallow land:

$$T_{c,f}^{\text{area}} = \min\!\left(A_{c,\text{fodder}}^{\text{Eurostat}},\, \max\!\left(0,\, \sum_{i \in c} A_{i,f}^{\text{cap}} - A_{c,\text{fallow}}^{\text{Eurostat}}\right)\right)$$

To distribute $T_{c,f}^{\text{area}}$ across cells without suppressing Mediterranean systems via permanent crops, relative fodder weights from the Baumert et al. (2025) expected crop-share maps are computed exclusively over arable residual classes $\mathcal{U}_{\text{arb}}$ (industrial crops, tobacco, and vegetables):

$$w_i^{\text{fod}} = \frac{p_{i,\text{fodder}}}{p_{i,\text{fodder}} + \sum_{u \in \mathcal{U}_{\text{arb}}} p_{i,u}}, \qquad \tilde{w}_i^{\text{fod}} = \max\!\left(w_i^{\text{fod}},\, 10^{-3}\right)$$

where $p_{i,\text{fodder}}$ combines arable green fodder and root fodder crop shares. Cell areas $A_{i,f} \le A_{i,f}^{\text{cap}}$ are allocated via capacity-constrained water-filling proportional to $\tilde{w}_i^{\text{fod}} A_{i,f}^{\text{cap}}$ until $\sum_{i \in c} A_{i,f} = T_{c,f}^{\text{area}}$. Sub-national yield gradients follow EPIC mown-grassland yields ($y_{i,f}^{\text{EPIC}}$, matched to the cell's cropland management intensity tier), while the national mean fodder yield is calibrated to Eurostat Economy-Wide Material Flow Accounts fodder crop extraction ($M_{c,\text{fodder}}^{\text{DM}}$, converted from fresh weight at 15% moisture using $0.85\,\text{t}\,\text{DM}\,\text{t}^{-1}$) within an agronomic envelope of $[3.5, 12.0]\,\text{t}\,\text{DM}\,\text{ha}^{-1}$ (or $[4.5, 12.0]\,\text{t}\,\text{DM}\,\text{ha}^{-1}$ where material flow fodder extraction is unreported):

$$\bar{y}_{c,f}^{\text{tgt}} = \min\!\left(12.0,\, \max\!\left(3.5,\, \frac{M_{c,\text{fodder}}^{\text{DM}}}{T_{c,f}^{\text{area}}}\right)\right), \qquad F_{i,f} = A_{i,f} \, y_{i,f}^{\text{EPIC}} \cdot \frac{\bar{y}_{c,f}^{\text{tgt}}}{\bar{y}_{c,f}^{\text{EPIC}}}$$

To avoid double-counting soil fluxes already represented on cropland, all pasture-side SOC and synthetic fertilizer $\text{N}_2\text{O}$ fluxes on temporary arable fodder are fixed to zero.

### 3.3 Carrying-Capacity Proxy and 2D Iterative Proportional Fitting
Total forage dry matter in cell–class $(i,g)$ is $F_{i,g} = A_{i,g} \, y_{i,g}^{\text{forage}}$ ($\text{t}\,\text{DM}\,\text{yr}^{-1}$). Under the default national calibration, a country-specific carrying-capacity coefficient $\gamma_c$ ($\text{t}\,\text{DM}\,\text{LSU}^{-1}\,\text{yr}^{-1}$) links total domestic forage supply to total FAOSTAT ruminant livestock units ($L_{c,s}^{\text{FAO}}$, using harmonized FAOSTAT LSU weights: 0.90 for EU-15 cattle, 0.60 for Eastern EU and Malta cattle, and 0.10 for sheep and goats):

$$\gamma_c = \frac{\sum_{i \in c} \sum_{g} F_{i,g}}{\sum_{s \in \mathcal{S}} L_{c,s}^{\text{FAO}}}, \qquad L_{i,g} = \frac{F_{i,g}}{\gamma_c}$$

where $\mathcal{S} = \{\text{dairy cattle}, \text{non-dairy cattle}, \text{sheep}, \text{goats}\}$. Rather than representing pure physiological grass intake, $\gamma_c$ acts as an endogenous spatial carrying-capacity proxy that absorbs national differences in concentrate supplementation, maize silage, and housed feeding. (An optional sub-national NUTS2 variant computes regional $\gamma_r$ clamped within $[0.25, 4.0]\,\gamma_c$ and renormalized to preserve $\sum_{i \in c} L_{i,g} = \sum_s L_{c,s}^{\text{FAO}}$.)

Species-level livestock units $L_{i,g,s}$ are disaggregated via two-dimensional Iterative Proportional Fitting (IPF; Fienberg/Sinkhorn–Knopp algorithm) minimizing the Kullback–Leibler divergence from a Eurostat NUTS2 prior seed matrix $P_{i,g,s}^{(0)} = L_{i,g} \, \pi_{r(i),s}^{\text{FSS}}$:

$$\min_{L_{i,g,s} \ge 0} \sum_{i,g,s} L_{i,g,s} \ln\!\left(\frac{L_{i,g,s}}{P_{i,g,s}^{(0)}}\right) \quad \text{subject to} \quad \sum_{s \in \mathcal{S}} L_{i,g,s} = L_{i,g} \;\;\forall (i,g), \qquad \sum_{i \in c, g} L_{i,g,s} = L_{c,s}^{\text{FAO}} \;\;\forall s \in \mathcal{S}$$

Here $\pi_{r(i),s}^{\text{FSS}}$ denotes the NUTS2 species LSU share derived from the Eurostat Farm Structure Survey (cattle, sheep, and goat herds) harmonized to NUTS 2016 boundaries, falling back to national FAOSTAT shares where NUTS2 priors are unavailable.

### 3.4 Milk and Ruminant Meat Reconciliation
Allocated animal heads $H_{i,g,s} = L_{i,g,s} / w_{c,s}^{\text{LSU}}$ (where $w_{c,s}^{\text{LSU}}$ is the species LSU conversion factor) drive meat production proportionally to national FAOSTAT carcass-weight slaughter ratios ($m_{i,g,s} = H_{i,g,s} \cdot \bar{m}_{c,s}$). For dairy cattle, spatial heterogeneity in milk productivity is incorporated via a NUTS2 dairy yield index $I_{r(i)}^{\text{milk}} = y_{r(i)}^{\text{FSS}} / \bar{y}_c^{\text{FSS}}$ computed from Eurostat regional milk production divided by regional dairy cow counts (normalized to a national head-weighted mean of 1.0), followed by a multiplicative national reconciliation factor ensuring exact agreement with FAOSTAT national milk totals.

---

## 4. Livestock, Pasture Soil, and Unified Agricultural GHG Accounting

Livestock non-$\text{CO}_2$ emissions ($\text{CH}_4$ from enteric fermentation and manure management; $\text{N}_2\text{O}$ from manure management, pasture/range/paddock deposition, and manure applied to soils) and nitrogen flows (excreted, left on pasture, treated in manure management systems, and applied to soils) are computed directly from allocated heads $H_{i,g,s}$ using country- and epoch-specific FAOSTAT per-head emission and excretion coefficients.

At the land-unit level (excluding temporary arable fodder, $g \neq f$), pasture mineral SOC $\text{CO}_2$ flux is computed identically to cropland ($\text{CO}_{2,i,g}^{\text{SOC}} = -\Delta\text{SOC}_{i,g} \cdot A_{i,g} \cdot \frac{44}{12}$). To isolate synthetic mineral fertilizer $\text{N}_2\text{O}$ without double-counting organic manure N already accounted for in livestock manure pathways, EPIC total applied N ($N_{i,g}^{\text{tot}}$) is decomposed by subtracting estimated organic manure N using a standard manure C:N ratio of 12:1, applied only to fertilized grassland classes $\mathcal{G}_{\text{fert}}$ (managed pastures, mown grasslands, and intensive heterogeneous mosaics):

$$N_{i,g}^{\text{synth}} = \max\!\left(0,\, N_{i,g}^{\text{tot}} - \frac{C_{i,g}^{\text{org}}}{12}\right) \cdot A_{i,g} \cdot \mathbb{I}[g \in \mathcal{G}_{\text{fert}}]$$

Direct and indirect synthetic $\text{N}_2\text{O}$ emissions are then evaluated from $N_{i,g}^{\text{synth}}$ using the same IPCC (2019) Tier 1 emission factors ($\text{EF}_1, \text{Frac}_{\text{GASF}}, \text{EF}_4, \text{Frac}_{\text{LEACH}}, \text{EF}_5$) as cropland.

Finally, 1 km cropland and pasture–livestock layers are combined across all agricultural grid cells for each epoch. Total agricultural GHG emissions ($\text{t}\,\text{CO}_2\text{e}\,\text{yr}^{-1}$) in cell $i$ under IPCC AR6 100-year Global Warming Potentials ($\text{GWP}_{\text{CH}_4} = 27$, $\text{GWP}_{\text{N}_2\text{O}} = 273$; AR5 and AR4 also supported) are:

$$\text{GHG}_i^{\text{agri}} = \underbrace{\left(\text{CO}_{2,i}^{\text{SOC,crop}} + \text{CO}_{2,i}^{\text{SOC,past}}\right)}_{\text{net mineral SOC }\text{CO}_2} + \text{GWP}_{\text{CH}_4}\left(\text{CH}_{4,i}^{\text{ent}} + \text{CH}_{4,i}^{\text{mms}}\right) + \text{GWP}_{\text{N}_2\text{O}}\left(\text{N}_2\text{O}_i^{\text{crop}} + \text{N}_2\text{O}_i^{\text{past,synth}} + \text{N}_2\text{O}_i^{\text{livestock}}\right)$$

System boundaries are strictly partitioned: cropland accounts for arable synthetic N and cropland SOC; pasture accounts for grassland synthetic N and grassland SOC (excluding temporary arable fodder); and livestock accounts for enteric $\text{CH}_4$, manure management, and manure N applied to soils.

---

## 5. Validation, Conservation Performance, and Methodological Caveats

Across all three benchmark epochs (2000, 2010, and 2018), national area, production, livestock, and GHG accounts are conserved to machine or solver precision (maximum relative deviation $\le 8.05 \times 10^{-7}$ for cropland targets and $\le 5.37 \times 10^{-13}$ for pasture–livestock targets). Independent evaluation of modeled NUTS2 total LSU against Eurostat Farm Structure Survey observations across 21–22 multi-region countries yields a median $r^2 = 0.716$ (Spearman $\rho = 0.818$) in 2000, $r^2 = 0.756$ ($\rho = 0.880$) in 2010, and $r^2 = 0.717$ ($\rho = 0.815$) in 2018. Under AR6, EU-26 net pasture–livestock GHG totals (excluding Cyprus and Malta, which have no modeled pasture–livestock allocation) decline from 278.95 Mt $\text{CO}_2\text{e}$ (2000) to 245.73 Mt $\text{CO}_2\text{e}$ (2010) and 240.33 Mt $\text{CO}_2\text{e}$ (2018).

Four structural caveats should be noted when interpreting the outputs:
1. **National Carrying-Capacity Calibration:** Because default $\gamma_c$ is calibrated at NUTS0, national differences in concentrate-fed and housed livestock intensity remain absorbed into $\gamma_c$ (2018 EU-26 range: 1.52–9.85 $\text{t}\,\text{DM}\,\text{LSU}^{-1}\,\text{yr}^{-1}$), which can create step changes across international borders even though biophysical forage yields and SOC remain smooth.
2. **AQUASTAT and ECIRA Irrigation Temporal Coverage:** Ten EU member states (Czechia, Germany, Estonia, Finland, Croatia, Lithuania, Latvia, Poland, Sweden, and the United Kingdom) begin reporting crop-level AQUASTAT irrigation between 2006 and 2010 (triggering an all-years average fallback in 2000), Luxembourg lacks AQUASTAT records, and the ECIRA irrigated-area raster series begins in 2010 (requiring 2010 carry-back for 2000).
3. **Coastal and Insular EPIC Imputations:** In Ireland (3.4% of grassland area) and the Netherlands (0.4%), small coastal and organic simulation units carry zero EPIC forage yield alongside missing soil and N entries; Cyprus borrows nearest Greek grassland simulation units, and both Cyprus and Malta lack EPIC cropland SOC data.
4. **Sub-National Feed Trade:** Explicit sub-national modeling of concentrate imports and inter-regional silage trade is outside the scope of the current version and remains a priority for future development.
