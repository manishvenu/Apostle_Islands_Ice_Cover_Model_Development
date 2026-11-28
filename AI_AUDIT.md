# AI AUDIT: published code (`public` branch)

> **The code published with the paper is on the [`public`](https://github.com/manishvenu/Apostle_Islands_Ice_Cover_Model_Development/tree/public) branch.** This note audits that code and data. Nothing here changes it; `public` stays frozen.

Venumuddula, M., Kirchner, K., Chen, A., Rood, R. B., & Gronewold, A. D. (2024). *Earth and Space Science*, 11(12). <https://doi.org/10.1029/2024EA003845>

The audit was done in November 2026 with an AI coding assistant (Claude Code), plus a second, independent AI review. Every finding below was checked against the code and data.

## Summary

**The published results hold.** The final Cox model (`coxfit3`) and beta model (`beta.expert`) re-run cleanly and give the same coefficients. The issues found are:
- data-quality notes on two inputs the published models use (1, 2)
- bugs that affect only the exploratory variable-selection steps (3, 4)
- maintenance problems that stop the code running today or past 2022 (5–8)

## Findings

### Inputs used by the published models

| # | Finding | Effect |
|---|---|---|
| 1 | **`Data/OLR.csv`: the 1972 and 1973 rows are copies of 1974.** `Data/README.md` says 1972, 1973 and 1978 were "filled based on nearby year". | `dec.OLR` is in the published Cox model, so winters 1973 and 1974 use filled values (2 of 50 winters). Disclosed in the data README; worth stating in any reuse. |
| 2 | **`Data/DuluthAirTemp1972_2021.csv`: the 2013–2022 rows differ from NOAA's current records.** Rebuilding monthly means from GHCN-Daily station USW00014913 (and from the threaded ACIS record "DLHthr", which agrees with it) matches the file exactly through 2012. From 2013 on, the file is warmer, by **+0.8 °F on average in December** (−0.29 to −1.55 °F per year) and less in other months. | `dec.airTemp` is in the published Cox model. Where those rows came from is unknown (an older download or a different processing step). The published results are as computed from this file. |

### Exploratory steps only (stepwise variable selection, not the published models)

| # | Finding | Effect |
|---|---|---|
| 3 | **`Data/TNH.csv` starts in 1950**, but `GatherTeleconnectionsAndLocalData.R` flattens it as if it started in 1972 and only trims from the end, so `dec.tnh` for winter W is December of W−23 | `dec.tnh` enters the stepwise Cox and beta selections. It is not in the published models. |
| 4 | **`dec.epo` is always −99.9** (NOAA's missing value; there's no December EP-NP index), and it goes into the exploratory steps unchanged as a number | same: exploratory only |

### Code that no longer runs, or only runs through 2022

| # | Finding | Effect |
|---|---|---|
| 5 | **The Nino3.4 and PDO URLs** (`esrl.noaa.gov/psd/gcos_wgsp/Timeseries/Data/{nino34.long.anom,pdo.long}.data`) **now return 404**, so `ModelDriver.R` stops while gathering data | `public` can't run as published. Working replacements: `psl.noaa.gov/data/correlation/{nina34.anom,pdo}.data`. These are similar but not identical products, and neither is in the published models. |
| 6 | **NOAA stopped updating the AMO series** (`amon.us.long.data`) in January 2023 | none for the paper; `aug.AMO` (a published Cox predictor) can't be extended past 2022 from that source |
| 7 | Fixed indices and names only fit data through 2022: `awssi[246:250] = awssi_raw[245]`, `time=c(1:255)`, `last_year = 2022`, `DuluthAirTemp1972_2021.csv` | none for the paper; they need changing to run with newer data |
| 8 | `IceCoverDataDriver.R`: `x[-which(...)]` returns an empty vector when nothing needs removing, and the loop that skips already-processed years removes every year; it also checks for `dailyIceCoverRedo.csv` but reads `dailyIceCover.csv` | not part of `ModelDriver.R` (the ice data ships pre-processed); matters only when rebuilding the ice record |

## Verification

- **Re-run:** `Code/ModelDriver.R` was run with R 4.2.2 and the `renv.lock` packages, changing only the two dead URLs (finding 5) so it can run. It gives the published Cox (`coxfit3`) and beta (`beta.expert`) models.
- **Water temperature:** monthly means from GLERL GLSEA reproduce `ModeledWaterTemperatureStitch.csv` exactly for the years checked (2010, 2021, 2022).
- **OLR and TNH:** the files match NOAA CPC (OLR "standardized" block; TNH December) for the years checked.
- **Ice record:** rebuilding from GLERL's daily ice grids with the paper's box and averaging gives the same format and day numbering as `dailyIceCover.csv`.

## Suggested notes for anyone reusing the published code

1. Replace the two dead URLs (finding 5) to run it.
2. Treat 1973–1974 `dec.OLR` as filled values (finding 1).
3. Air temperatures for 2013–2022 don't match NOAA's current data (finding 2); results that depend on December air temperature could shift slightly with today's NOAA values.
4. Ignore `dec.tnh` and `dec.epo` in the exploratory selection tables (findings 3, 4).
