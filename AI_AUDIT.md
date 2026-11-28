# AI AUDIT: `forecast` branch

> **The code published with the paper is on the [`public`](https://github.com/manishvenu/Apostle_Islands_Ice_Cover_Model_Development/tree/public) branch.** Nothing in this note changes it.

The `forecast` branch (data past 2022, the forecast scripts, the website and the workflow) was written with an AI coding assistant (Claude Code), starting 2026-11-27. This note records:

- **A.** every mistake the AI made while building it, how each was caught, and how it was fixed
- **B.** problems found in the original code (left unfixed on purpose)
- **C.** an independent review of the finished branch and what was done about each finding
- **D.** what was verified
- **E.** known limitations

Keep it up to date whenever AI-written changes are made.

**Most important lesson:** the worst mistake (A14, the 2023 ice record in the wrong order) passed every check the AI ran on its own work and was caught only by an independent reviewer. Treat review by someone, or something, that didn't write the code as a required step.

## A. Mistakes made by the AI while building this branch

| # | Mistake | How it was caught | Fix | Did it reach results? |
|---|---|---|---|---|
| A1 | Edited the original R files with a script that converted their Windows line endings (CRLF) to LF, so every line showed as changed (531 lines instead of 9) | `git diff --stat` | Redid the edits keeping CRLF | No: caught before commit |
| A2 | `Forecast/Containerfile` deleted renv's cache after restoring, but renv installs packages as links into that cache, so the image's library was empty | `library(tidyverse)` failed | Turned the renv cache off | No |
| A3 | `update_data.R`: `write_rows()` took its arguments in the wrong order for use in a `%>%` pipe | crash | Swapped the argument order | No |
| A4 | `update_data.R`: `writeLines(..., sep = eol_of(path))` emptied the file before `eol_of()` read it, so a test copy of `DuluthAirTemp.csv` was truncated | crash, then inspected the file | Detect the line ending before writing. The file was a test copy, restored from git | No |
| A5 | `update_data.R`: the TNH file's column-header line was read as data | crash | Keep only lines that start with a year | No |
| A6 | `update_data.R`: asked ERDDAP for data past its newest month (404) | crash | Use ERDDAP's `last` | No |
| A7 | `update_data.R`: rewriting the spreadsheets dropped the byte-order mark at the start of `AMO.csv` and `OLR.csv` | diff showed "removed" lines where only additions were expected | Keep the BOM | No: caught before commit |
| A8 | New rows formatted inconsistently (`-99.90` vs `-99.9`) | reading the output | Format each value separately | No (values were equal) |
| A9 | **The AWSSI edit changed the paper's behaviour.** The original holds the 2019–20 value in place of 2020–21 (`awssi[246:250] = awssi_raw[245]`); the first edit used the real 2020–21 value. The paper's exploratory manual beta stepwise then selected 5 variables instead of 4 | **reproduction check** (D) | Keep the original line for `last_year <= 2022` | No: fixed before publishing |
| A10 | The container's 2023 root certificates lacked the root used by `mrcc.purdue.edu` (AWSSI) | SSL error | Upgrade `ca-certificates` in the image | No |
| A11 | The Containerfile used `curl`, which the base image doesn't have | build failed | Download Quarto with R | No |
| A12 | Planned a monthly scheduled workflow on `forecast`, but GitHub only runs schedules from the default branch | checked before relying on it | Made `forecast` the default branch (owner's decision); `public` untouched | No |
| A13 | The first push of the workflow was rejected: the token lacked the `workflow` scope | push error | The owner granted the scope; pushed with the `gh` credential | No |
| **A14** | **The 2023 ice record was stored out of order.** GLERL's `grid2023.zip` lists Feb 4, 2023 after May 18, and `update_data.R` used zip order. The paper's 10-day mean works in row order, so winter 2022–23 was recorded as "no onset, peak 88.6%" instead of **onset Feb 9, 2023, peak 90.1%**. 2023 is training data for every later hindcast | **independent review** (C1) | Sort the daily grids by date; rebuild every post-2022 winter from GLERL on each run; stop if day numbers don't increase within a winter | **Yes**: the first hindcasts (2023–2026) were wrong. They were committed to the branch but never published. Corrected numbers: 2024 P(onset) 5.5% → 5.8%, 2025 7.2% → 8.1%, 2026 61.8% → 65.3% |
| A15 | The workflow used `quarto-dev/quarto-actions/setup`, which needs `wget` and `sudo`; the R container has neither | two failed CI runs; also flagged by the review (C2) | Install Quarto's `.deb` with `dpkg` | No |
| A16 | While fixing A14, added a rule "a winter must have charts into May", which dropped the very warm 2024 winter (charts end April 25 because the ice was gone) | output said "winter 2024 incomplete" | Require at least 60 daily charts instead; on any download problem, keep the existing rows | No: caught in the same run |
| A17 | Docs claimed the branch reproduces "the paper" exactly. It reproduces `public` patched with the two replacement URLs, which feed the exploratory steps (not the published models) | independent review (I1) | Reworded in `Forecast/README.md` and below | No (wording only) |
| A18 | The website said "if it comes, most likely around <date>" for the unconditional 50% date, which isn't the same thing | independent review (I3) | Relabelled "date by which onset is 50% likely" | No: never published |
| A19 | Docs said the air-temperature mismatch was "~0.4 °F on average", which hid a fixed **+0.8 °F December** offset in a Cox predictor | independent review (I2) | Disclosed explicitly; the owner chose to use NOAA as-is | No (wording) |

Mistakes in the same session that didn't touch this repository (moving the GLHE server, shell slips on the dev machines) were reported to the owner directly.

## B. Problems in the original code (found, not fixed)

The `public` branch is frozen, so these are documented, not changed.

| # | Problem | Effect on the paper's results |
|---|---|---|
| B1 | `Data/OLR.csv`: the 1972 and 1973 rows are copies of 1974 (filled, per `Data/README.md`) | `dec.OLR` **is** in the published Cox model, so winters 1973 and 1974 use filled values. 2 of 50 winters; documented in the data README |
| B2 | `Data/TNH.csv` starts in 1950, but the code treats it as starting in 1972, so `dec.tnh` for winter W is really December of W−23 | exploratory stepwise only; not in the published models |
| B3 | `dec.epo` is always −99.9 (there's no December EP-NP value), and the paper fed it unchanged into the exploratory steps | exploratory stepwise only |
| B4 | The Nino3.4 and PDO URLs return 404, so `public` cannot run as published | worked around on `forecast`; not in the published models |
| B5 | NOAA stopped the AMO series in January 2023 | none for the paper; `aug.AMO` is recomputed for 2023 on (E) |
| B6 | The paper's Duluth air temperatures for 2013–2022 are warmer than every NOAA source available today (December +0.8 °F on average); 2010–2012 match exactly | unknown provenance; the paper's numbers are as published |
| B7 | Fixed indices (`awssi[246:250]`, `time=c(1:255)`) and file names only work through 2022 | none for the paper; generalised on `forecast` |
| B8 | `IceCoverDataDriver.R`: `x[-which(...)]` empties the vector when nothing needs removing, and its skip-already-processed-years loop looks inverted | not used by `forecast` |

**None of these change the paper's published results as published.** B1 and B6 are data-quality notes about inputs the published models use.

## C. Independent review of the finished branch

A separate reviewer, with no access to the AI's reasoning, reviewed `git diff public...forecast` on 2026-11-27. It re-ran the forecast and reproduced the committed numbers before reporting.

| # | Severity | Finding | What was done |
|---|---|---|---|
| C1 | critical | 2023 ice rows out of order, so a real onset was lost | Fixed (A14) |
| C2 | critical | The workflow can't install Quarto in the container | Fixed (A15) |
| I1 | important | The reproduction claim overstated (replacement Nino3.4/PDO series) | Reworded (A17) |
| I2 | important | New Duluth air temperatures about 0.8 °F colder than the paper's December values | Disclosed; the owner chose NOAA as-is (A19) |
| I3 | important | "If it comes, most likely around" mislabelled | Relabelled (A18) |
| I4 | important | The full forecast (mid-January) can arrive after onset has already happened, and it doesn't use ice observed so far | Disclosed on the forecast page, with a link to the GLERL ice charts |
| I5 | important | No checks before the automatic commit; a partial winter could stick; workflow-wide permissions | Sanity range checks added (failure stops the run before committing); post-2022 winters rebuilt every run; each data source fails soft (keeps its rows); permissions moved to job level. Actions are still pinned by tag, not SHA (accepted) |
| M1 | minor | The Cox and Beta results can look contradictory | Explained on the forecast page |
| M2 | minor | A winter was neither "this winter" nor "past" between June 1 and 14 | `forecast.R` uses the same June 15 boundary as `update_data.R` |
| M3 | minor | "Early outlook in October" isn't achievable while EPO lags | Wording: appears once September EPO is published (often Nov–Dec) |
| M4 | minor | A day with no valid ice cells becomes an NA row | Same as the paper's behaviour; harmless (`na.omit`) |
| M5 | minor | AMO reconstruction: the box ends at 2°W, a possible Pacific corner, OLS shrinks variance (slope 0.81), and the time term keeps extrapolating | Accepted for now and disclosed (r = 0.958). Revisit if the August residuals for 2013–2022 show drift |

The reviewer checked these and found no problems:
- the original files keep CRLF, and the edits are minimal and equivalent at 2022
- the paper's data rows are byte-identical
- ice day numbering, the grid box and the grid format match the paper
- the OLR and TNH rows match CPC
- predictor years line up with the right winters
- forecasts are truly out-of-sample
- the model definitions match `CoxModel.R` and `BetaModel.R`
- missing predictors are handled

## D. What was verified

- **Reproduction:** `Code/ModelDriver.R` with `APIM_LAST_YEAR=2022` on `forecast`, compared with `public` (with only its two dead URLs replaced so it can run). Same R 4.2.2 and `renv.lock` packages, same day's downloads. Identical: the published Cox (`coxfit3`) and Beta (`beta.expert`) coefficients, the stepwise Cox selection, the manual beta stepwise, every onset date and every seasonal maximum.
- **Paper data untouched:** `git diff public...forecast -- Data` contains only added lines.
- **New data vs old method:** GLSEA monthly means reproduce the paper's water temperatures exactly (2010, 2021, 2022). The GLERL grids for 2023–2026 have the same format as the paper's. The recomputed AMO tracks NOAA's index over 1973–2022 with r = 0.958.
- **Out-of-sample:** each winter is forecast from a model fitted only on earlier winters.
- **Independent review:** section C. The reviewer's corrected numbers match the final run.

## E. Known limitations

- **AMO after 2022 is a reconstruction** (r = 0.958 with NOAA's index over 1973–2022); see M5.
- **Duluth air temperature** for 2023 on comes from NOAA as published, which runs about 0.8 °F colder in December than the paper's 2013–2022 rows. Forecast onset chances may lean about 5 points low.
- **EPO** (in both models) is published months late, so the early outlook may not appear until November–December.
- The full forecast arrives around mid-January and does not account for ice that has already formed.
- Onset-probability curves stop at the latest onset day in the training data (around March 1).
- About 50 winters is a small record. Skill on 2023–2026 was mixed: it called 2024 (no ice) well and missed the late 2025 onset (8%). See "Past forecasts" on the website.
