# AI AUDIT: `forecast` branch

> **The code published with the paper is on the [`public`](https://github.com/manishvenu/Apostle_Islands_Ice_Cover_Model_Development/tree/public) branch.** Nothing in this note changes it.

The `forecast` branch (data past 2022, the forecast scripts, the website and the workflow) was written with an AI coding assistant (Claude Code), starting 2026-11-27. This note records:

- **A.** every mistake the AI made while building it, how each was caught, and how it was fixed
- **B.** problems found in the original code (left unfixed on purpose)
- **C.** an independent review of the finished branch and what was done about it
- **D.** what was verified
- **E.** known limitations

Keep it up to date whenever AI-written changes are made.

## A. Mistakes made by the AI while building this branch

| # | Mistake | How it was caught | Fix | Could it have reached results? |
|---|---|---|---|---|
| A1 | Edited the original R files with a script that converted their Windows line endings (CRLF) to LF, so every line showed as changed (531 lines instead of 9) | `git diff --stat` | Redid the edits keeping CRLF; the diff became 9 lines | No: caught before commit |
| A2 | `Forecast/Containerfile` deleted renv's cache after restoring, but renv installs packages as links into that cache, so the image's library was empty | `library(tidyverse)` failed in the container | Turned the renv cache off so packages are copied into the image | No |
| A3 | `update_data.R`: `write_rows()` took its arguments in the wrong order for use in a `%>%` pipe | crash on first run | Swapped the argument order | No |
| A4 | `update_data.R`: `writeLines(..., sep = eol_of(path))` emptied the file before `eol_of()` read it, so a test copy of `DuluthAirTemp.csv` was truncated | crash, then inspected the file | Detect the line ending before writing. The truncated file was only the test copy on the dev machine and was restored from git | No |
| A5 | `update_data.R`: the TNH file's column-header line was read as data, so the year column became text | crash (join type mismatch) | Keep only lines that start with a year | No |
| A6 | `update_data.R`: asked ERDDAP for ERSSTv5 data past its newest month, which returns 404 | crash | Use ERDDAP's `last` | No |
| A7 | `update_data.R`: rewriting the spreadsheets dropped the byte-order mark (BOM) at the start of `AMO.csv` and `OLR.csv` | the diff showed 2 "removed" lines where only additions were expected | Keep the BOM | No: caught before commit |
| A8 | `update_data.R`: new rows were formatted inconsistently (`-99.90` vs `-99.9`), because `apply()` turns a whole row into text first | reading the output | Format each value separately | No (values were equal) |
| A9 | **The AWSSI edit changed the paper's behaviour.** The original holds the 2019–20 severity value in place of 2020–21 (`awssi[246:250] = awssi_raw[245]`); the first version of the edit used the real 2020–21 value instead. The published Cox and Beta models were unaffected, but the paper's exploratory manual beta stepwise selected a different set of variables (5 vs 4) | **reproduction check** (section D) | Keep the original line for `last_year <= 2022`, pad only for later years; the reproduction then matched exactly | Yes, for reproducing the exploratory step only; fixed before publishing |
| A10 | The container's root certificates (2023) did not include the root used by `mrcc.purdue.edu` (AWSSI), so the download failed | SSL error in R | Upgrade `ca-certificates` in the image | No |
| A11 | The Containerfile used `curl`, which the base image doesn't have | build failed | Download Quarto with R instead | No |
| A12 | Planned a monthly scheduled workflow on the `forecast` branch, but GitHub only runs schedules from the default branch | checked before relying on it | Made `forecast` the default branch (owner's decision); `public` is untouched | No |
| A13 | The first push of the workflow was rejected, because the GitHub token lacked the `workflow` scope | push error | The owner granted the scope (`gh auth refresh -h github.com -s workflow`) | No |

Mistakes in the same session that didn't touch this repository (moving the GLHE server, shell slips on the dev machines) were reported to the owner directly.

## B. Problems in the original code (found, not fixed)

The `public` branch is frozen, so these are documented, not changed.

| # | Problem | Effect |
|---|---|---|
| B1 | `Data/TNH.csv` starts in 1950 while every other series starts in 1972. `GatherTeleconnectionsAndLocalData.R` only trims from the end, so `dec.tnh` for winter W is really December of W−23 | TNH is not in the published Cox or Beta model; it affects only the exploratory stepwise steps |
| B2 | The Nino3.4 and PDO URLs (`esrl.noaa.gov/.../gcos_wgsp/...`) now return 404, so the `public` code cannot run as published | worked around on `forecast` (new PSL URLs); the indices are not in the published models |
| B3 | NOAA stopped updating the AMO series in January 2023 | `aug.AMO` is in the published Cox model; recomputed from ERSSTv5 for 2023 on (section E) |
| B4 | The paper's `DuluthAirTemp` rows for 2015–2022 differ from NOAA's current GHCN-Daily values by about 0.4 °F on average (up to 1 °F), while 2010 and earlier match exactly | probably a different download at the time. Left unchanged; new years use GHCN-Daily |
| B5 | Several fixed indices (`awssi[246:250]`, `time=c(1:255)`) and file names only work for data through 2022 | made general on `forecast` without changing 2022 results |
| B6 | `IceCoverDataDriver.R` removes missing cells with `x[-which(...)]`, which returns an empty vector when nothing needs removing; its loop that skips already-processed years also looks inverted | not used by `forecast`, which reads the ice grids its own way |

## C. Independent review of the finished branch

*(Being filled in: a separate reviewer with no access to the AI's reasoning reviewed `git diff public...forecast`.)*

## D. What was verified

- **Reproduction:** `Code/ModelDriver.R` with `APIM_LAST_YEAR=2022` on `forecast`, compared with `public` (with only the two dead URLs fixed so it can run). Same R 4.2.2 and `renv.lock` packages, same day's downloads. Identical: the published Cox (`coxfit3`) and Beta (`beta.expert`) coefficients, the stepwise Cox selection, the manual beta stepwise, every onset date and every seasonal maximum.
- **Paper data untouched:** `git diff public...forecast -- Data` contains only added lines, no changed or removed ones.
- **New data vs old method:** GLSEA monthly means reproduce the paper's water temperature rows exactly (2010, 2021, 2022). The GLERL ice grids for 2023–2026 have the same format as the paper's years. The recomputed AMO tracks NOAA's index over 1973–2022 with r = 0.958.
- **Out-of-sample:** each winter is forecast from a model fitted only on earlier winters (`forecast.R`, `observed %>% filter(winter < W)`).

## E. Known limitations

- **AMO after 2022 is a reconstruction**, not NOAA's official index (r = 0.958 over 1973–2022).
- **EPO** (in both models) is published by PSL months late, so the early outlook may not appear until December or later.
- Onset-probability curves on the website stop at the latest onset day seen in the training data (around March 1), because the Cox model has no information after that.
- About 50 winters is a small record. The model's skill on 2023–2026 was mixed: it called 2024 (no ice) well and missed the late 2025 onset. See the website's "Past forecasts" page.
