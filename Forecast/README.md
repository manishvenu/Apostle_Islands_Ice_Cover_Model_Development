# APIM forecast

> **The paper's code is on the [`public`](https://github.com/manishvenu/Apostle_Islands_Ice_Cover_Model_Development/tree/public) branch.** This `forecast` branch runs the same model as a yearly forecast. Draft PR #3 (`forecast` → `public`) exists only to show the diff and is **never merged**.

Website: <https://apim.venumuddula.com> (built from `site/`).

## How it runs

A GitHub workflow (`.github/workflows/forecast.yml`) runs on the 15th of every month. It can also be started by hand from Actions → Forecast → Run workflow. Each run:

1. **`Forecast/update_data.R`** adds new months and winters to the spreadsheets in `Data/`. Rows up to 2022 (the paper's data) are never changed.
2. **`Forecast/forecast.R`** fits the published Cox (onset) and Beta (peak ice) models on all earlier winters, then predicts each winter since 2022 and the coming one. Results go to `Forecast/output/`.
   **`Forecast/figures.R`** runs the paper's own `Code/ModelDriver.R` and `Code/PlotCode/` with data through the latest winter, in a scratch copy (so `Plots/` is untouched), and saves the manuscript figures as PNGs in `site/figures/`.
3. The new data and results are committed to this branch, and `site/` is rendered with Quarto and published to GitHub Pages.

A push that only changes `site/` rebuilds the website without rerunning the model. To edit the website, change the `.qmd` files in `site/`; they are Markdown with small R chunks.

### Over a winter

| When | What appears |
|---|---|
| ~October | Early outlook (Beta model: peak ice, chance of no safe ice). Needs August lake temperature and September EPO; PSL publishes EPO a few months late. |
| ~mid-January | Full forecast (Cox model: chance and timing of onset). Needs December data. |
| after June 15 | The finished winter is added to the ice record and becomes a "past forecast". |

## Running it yourself

There's no need to install R: `Forecast/Containerfile` has R 4.2.2, the `renv.lock` packages and Quarto.

```bash
podman build -t apim -f Forecast/Containerfile .         # or docker
podman run --rm -v "$PWD:/apim" apim Rscript Forecast/update_data.R
podman run --rm -v "$PWD:/apim" apim Rscript Forecast/forecast.R
podman run --rm -v "$PWD:/apim" apim Rscript Forecast/figures.R
podman run --rm -v "$PWD:/apim" apim quarto render site   # website in site/_site
```

In RStudio, open the project and source the two scripts in the same order.

To check that this branch still reproduces the paper:

```bash
APIM_LAST_YEAR=2022 Rscript Code/ModelDriver.R   # same results as the public branch
```

## Changes to the original code

These are the only edits to files that exist on `public`:

| File | Change | Why |
|---|---|---|
| `Code/ModelDriver.R` | `last_year` reads env `APIM_LAST_YEAR` (default 2022) | run past 2022 without editing the code |
| `Code/ModelDriver.R` | removed the `install.packages(...)` call | packages come from renv |
| `Code/ModelDriver.R`, `GatherTeleconnectionsAndLocalData.R` | `DuluthAirTemp1972_2021.csv` renamed `DuluthAirTemp.csv` | the file now continues past 2021 |
| `GatherTeleconnectionsAndLocalData.R` | Nino3.4 and PDO URLs changed to `psl.noaa.gov/data/correlation/{nina34.anom,pdo}.data` | the old `gcos_wgsp` URLs return 404 (neither index is in the published models) |
| `GatherTeleconnectionsAndLocalData.R` | the AWSSI hold `awssi[246:250] = awssi_raw[245]` now only applies when `last_year <= 2022`; later years are padded with the latest season | the fixed indices only fit 2022 |
| `GatherTeleconnectionsAndLocalData.R` | `time=c(1:255)` becomes `seq_along(year_column)` | the fixed length only fits 2022 |
| `GatherTeleconnectionsAndLocalData.R` | the trim loop becomes `length(x) = number_of_years*5` | trims as before, and pads with NA when a series is not published yet |

With `APIM_LAST_YEAR=2022`, `ModelDriver.R` on this branch gives identical results to `public` (with only `public`'s two dead URLs fixed so it can run): every coefficient of the published Cox and Beta models, the stepwise selections, and the onset dates. This was checked on 2026-11-27 (see `AI_AUDIT.md`). The published final models do not use Nino3.4 or PDO, so they are exactly the paper's. The exploratory stepwise steps do see the replacement Nino3.4/PDO series, which are not the paper's exact products.

## Data after 2022

| Input | Source | Note |
|---|---|---|
| Ice cover | GLERL daily ice grids | same area and averaging as `IceCoverDataDriver.R` |
| Duluth air temperature | GHCN-Daily USW00014913, monthly mean of (TMAX+TMIN)/2 | matches the paper's rows through 2012. The paper's 2013–2022 rows are warmer than every NOAA source today, by **+0.8 °F on average in December** (a Cox predictor) and less in other months. The source of those rows is unknown. New years use NOAA as-is, which is the owner's decision, so forecasts may lean slightly cold (about −5 points of onset probability) |
| Lake Superior surface temperature | GLERL GLSEA (`apps.glerl.noaa.gov/coastwatch/...`) | reproduces the paper's rows exactly |
| OLR, TNH | CPC | as before |
| AMO | **recomputed** from ERSSTv5 (NOAA ERDDAP) | NOAA's series stopped Jan 2023; calibrated to it over 1973–2022, r = 0.958 (`amo_calibration.json`) |
| AO, NAO, PNA, EPO, SOI, Nino3.4, PDO, AWSSI | read live by the original code | EPO arrives months late |
