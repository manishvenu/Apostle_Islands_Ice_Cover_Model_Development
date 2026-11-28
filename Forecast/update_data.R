#----------------------------------------------------------------------------------------------
# UPDATE INPUT DATA PAST THE PAPER (2022)
#----------------------------------------------------------------------------------------------
# Extends the hand-maintained spreadsheets in Data/ with new years, from the same sources the
# paper used (see Data/README.md). Rows for years up to `frozen_through` are the paper's data
# and are copied through byte for byte; only later rows are (re)written. A month is filled in
# only once it has fully ended, so re-running this is safe and only ever adds data.
#
#   Rscript Forecast/update_data.R        (run from the project folder)
#
# Notes on method (also on the website's About page):
# - Duluth air temperature: monthly mean of daily (TMAX + TMIN) / 2, GHCN-Daily USW00014913.
#   This reproduces the paper's rows up to ~2010 exactly; its 2015-2022 rows differ from this
#   by ~0.4 F on average (a different download at the time), so those rows are left as they are.
# - Lake Superior surface water temperature: monthly mean of GLERL GLSEA daily lake averages
#   (reproduces the paper's 2010-2022 rows exactly; the file moved to apps.glerl.noaa.gov).
# - OLR: CPC "standardized" block. TNH: CPC, December only (other months -99.9 as before).
# - AMO: NOAA stopped the series in Jan 2023. New values are recomputed from ERSSTv5 (see
#   amo_from_ersst() below) and calibrated against the old index over 1973-2022.
# - Ice cover: GLERL daily ice grids, same Apostle Islands box and averaging as
#   Code/IceCoverDataDriver.R. A winter is added once it is over (after June 15).
#----------------------------------------------------------------------------------------------

suppressPackageStartupMessages({
  library(tidyverse)
  library(lubridate)
  library(jsonlite)
})

data_dir <- "Data"
frozen_through <- 2022
today <- Sys.Date()
first_new <- frozen_through + 1
month_cols <- c("Aug", "Sep", "Oct", "Nov", "Dec")

month_done <- function(y, m) ceiling_date(make_date(y, m, 1), "month") <= today

# Monthly values (Year, m, v) -> one Year,Aug..Dec row per year > frozen_through, NA if missing.
to_rows <- function(monthly) {
  years <- first_new:year(today)
  monthly %>%
    filter(Year %in% years, m %in% 8:12, month_done(Year, m)) %>%
    right_join(expand_grid(Year = years, m = 8:12), by = c("Year", "m")) %>%
    mutate(col = month_cols[m - 7]) %>%
    select(Year, col, v) %>%
    pivot_wider(names_from = col, values_from = v) %>%
    select(Year, all_of(month_cols)) %>%
    arrange(Year) %>%
    filter(if_any(all_of(month_cols), ~ !is.na(.x)))
}

# The spreadsheets were saved on Windows (CRLF); keep whatever a file already uses.
eol_of <- function(path) if (grepl("\r", readChar(path, 2000, useBytes = TRUE), useBytes = TRUE)) "\r\n" else "\n"

# Rewrite one Year,Aug..Dec spreadsheet: keep its header and frozen rows verbatim, then new rows.
write_rows <- function(rows, file, digits = 6) {
  path <- file.path(data_dir, file)
  lines <- readLines(path, warn = FALSE)
  first_field <- suppressWarnings(as.numeric(sub(",.*", "", lines)))
  header <- lines[1]
  if (identical(readBin(path, "raw", 3), as.raw(c(0xef, 0xbb, 0xbf))) && !startsWith(header, "\ufeff")) {
    header <- paste0("\ufeff", header) # keep the byte-order mark Excel wrote
  }
  keep <- c(header, lines[-1][!is.na(first_field[-1]) & first_field[-1] <= frozen_through])
  fmt <- function(x) ifelse(is.na(x), "NA", as.character(round(x, digits)))
  new <- vapply(seq_len(nrow(rows)), function(i) {
    paste(c(rows$Year[i], fmt(unlist(rows[i, month_cols]))), collapse = ",")
  }, character(1))
  eol <- eol_of(path) # read before writeLines empties the file
  writeLines(c(keep, new), path, sep = eol)
  latest <- if (nrow(rows)) {
    last <- tail(rows, 1)
    paste(tail(month_cols[!is.na(unlist(last[month_cols]))], 1), last$Year)
  } else "-"
  message(sprintf("%-36s %d row(s) after %d, latest month %s", file, length(new), frozen_through, latest))
}

#----------------------------------------------------------------------------------------------
# DULUTH AIR TEMPERATURE (F)
#----------------------------------------------------------------------------------------------
air <- read.csv(paste0(
  "https://www.ncei.noaa.gov/access/services/data/v1?dataset=daily-summaries",
  "&stations=USW00014913&dataTypes=TMAX,TMIN&units=standard&format=csv",
  "&startDate=", first_new, "-08-01&endDate=", today))
air %>%
  filter(!is.na(TMAX), !is.na(TMIN)) %>%
  mutate(d = ymd(DATE), Year = year(d), m = month(d)) %>%
  group_by(Year, m) %>%
  summarise(v = mean((TMAX + TMIN) / 2), .groups = "drop") %>%
  to_rows() %>%
  write_rows("DuluthAirTemp.csv", digits = 8)

#----------------------------------------------------------------------------------------------
# LAKE SUPERIOR SURFACE WATER TEMPERATURE (C), GLSEA
#----------------------------------------------------------------------------------------------
glsea <- read.csv("https://apps.glerl.noaa.gov/coastwatch/webdata/statistic/csv/all_year_glsea_avg_s_C.csv",
                  check.names = FALSE)
names(glsea)[1] <- "doy"
glsea %>%
  pivot_longer(-doy, names_to = "Year", values_to = "t") %>%
  mutate(Year = as.integer(Year)) %>%
  filter(!is.na(t)) %>%
  mutate(m = month(make_date(Year, 1, 1) + doy - 1)) %>%
  group_by(Year, m) %>%
  summarise(v = mean(t), .groups = "drop") %>%
  to_rows() %>%
  write_rows("ModeledWaterTemperatureStitch.csv", digits = 8)

#----------------------------------------------------------------------------------------------
# OUTGOING LONGWAVE RADIATION (standardized), CPC
#----------------------------------------------------------------------------------------------
olr_lines <- readLines("https://www.cpc.ncep.noaa.gov/data/indices/olr")
std_start <- grep("STANDARDIZED", olr_lines)
olr_tbl <- olr_lines[(std_start + 1):length(olr_lines)]
olr_tbl <- olr_tbl[grepl("^ ?[12][0-9]{3}", olr_tbl)]
read.fwf(textConnection(olr_tbl), widths = c(4, rep(6, 12)), col.names = c("Year", 1:12)) %>%
  pivot_longer(-Year, names_to = "m", values_to = "v") %>%
  mutate(m = as.integer(sub("X", "", m)), v = ifelse(v <= -999, NA, v)) %>%
  to_rows() %>%
  write_rows("OLR.csv", digits = 1)

#----------------------------------------------------------------------------------------------
# TROPICAL/NORTHERN HEMISPHERE (December only), CPC
#----------------------------------------------------------------------------------------------
tnh_lines <- readLines("https://ftp.cpc.ncep.noaa.gov/wd52dg/data/indices/tnh_index.tim")
tnh <- read.table(text = grep("^ *[12][0-9]{3} ", tnh_lines, value = TRUE), col.names = c("Year", "m", "v"))
tnh %>%
  mutate(v = ifelse(m == 12 & v > -99, v, NA)) %>%
  to_rows() %>%
  mutate(across(c(Aug, Sep, Oct, Nov), ~ -99.9)) %>%
  write_rows("TNH.csv", digits = 2)

#----------------------------------------------------------------------------------------------
# ATLANTIC MULTIDECADAL OSCILLATION, recomputed from ERSSTv5
#----------------------------------------------------------------------------------------------
# NOAA's AMO (Enfield et al. 2001; psl.noaa.gov/data/timeseries/AMO) is the area-weighted mean
# North Atlantic SST (0-70N), detrended. It stopped in Jan 2023. We take the same box from
# ERSSTv5 (NOAA ERDDAP), remove the 1973-2022 monthly climatology, and map it onto the old
# index with a linear fit (anomaly + linear time term, which stands in for the detrending)
# over 1973-2022. The fit and its correlation are saved to Forecast/amo_calibration.json.

ersst_box <- function(from, to) {
  url <- paste0("https://coastwatch.pfeg.noaa.gov/erddap/griddap/nceiErsstv5.csv?sst",
                "%5B(", from, "):1:", if (to == "last") "last" else paste0("(", to, ")"), "%5D%5B(0.0)%5D%5B(0):1:(70)%5D%5B(280):1:(358)%5D")
  read.csv(url, skip = 2, header = FALSE, col.names = c("time", "depth", "lat", "lon", "sst")) %>%
    filter(!is.na(sst), !(lon == 280 & lat <= 8)) %>%  # drop the Pacific corner west of Panama
    mutate(d = as.Date(substr(time, 1, 10)), Year = year(d), m = month(d)) %>%
    group_by(Year, m) %>%
    summarise(sst = weighted.mean(sst, cos(lat * pi / 180)), .groups = "drop")
}

calibration_file <- "Forecast/amo_calibration.json"
if (!file.exists(calibration_file)) {
  message("Calibrating AMO against the old NOAA index (one time, downloads ~50 MB)...")
  old <- read.csv(file.path(data_dir, "AMO.csv"), fileEncoding = "UTF-8-BOM") %>%
    pivot_longer(-Year, names_to = "mon", values_to = "amo") %>%
    mutate(m = match(mon, month_cols) + 7) %>%
    filter(Year >= 1973, Year <= frozen_through)
  box <- ersst_box("1973-01-01", paste0(frozen_through, "-12-31"))
  clim <- box %>% group_by(m) %>% summarise(clim = mean(sst))
  fit_df <- box %>% left_join(clim, by = "m") %>% mutate(anom = sst - clim, t = Year + (m - 0.5) / 12) %>%
    inner_join(old, by = c("Year", "m"))
  fit <- lm(amo ~ anom + t, data = fit_df)
  write_json(list(climatology = setNames(as.list(clim$clim), clim$m), coefficients = as.list(coef(fit)),
                  r = cor(fitted(fit), fit_df$amo), n_months = nrow(fit_df),
                  period = paste0("1973-", frozen_through), source = "ERSSTv5 via coastwatch.pfeg.noaa.gov ERDDAP (nceiErsstv5)"),
             calibration_file, auto_unbox = TRUE, digits = NA, pretty = TRUE)
}
cal <- read_json(calibration_file)
message(sprintf("AMO calibration: r = %.3f over %s", cal$r, cal$period))
ersst_box(paste0(first_new, "-08-01"), "last") %>% # "last" = newest month ERDDAP has
  mutate(clim = unlist(cal$climatology)[as.character(m)],
         v = cal$coefficients[["(Intercept)"]] + cal$coefficients$anom * (sst - clim) +
           cal$coefficients$t * (Year + (m - 0.5) / 12)) %>%
  to_rows() %>%
  write_rows("AMO.csv", digits = 3)

#----------------------------------------------------------------------------------------------
# APOSTLE ISLANDS ICE COVER (GLERL daily grids)
#----------------------------------------------------------------------------------------------
# Same box, values and day numbering as Code/IceCoverDataDriver.R, but reads each daily grid
# straight out of the zip (no 700 MB unzip per winter) and only adds whole winters.

ice_file <- file.path(data_dir, "dailyIceCover.csv")
ice <- read.csv(ice_file, header = FALSE)
have <- unique(na.omit(ice$V4))
last_complete_winter <- year(today) - (today < make_date(year(today), 6, 15))
winters <- setdiff(first_new:last_complete_winter, have)

if (length(winters)) {
  latitude <- as.numeric(scan(file.path(data_dir, "IceCoverData/1024_latgrid.txt"), what = "double()", quiet = TRUE))
  longitude <- as.numeric(scan(file.path(data_dir, "IceCoverData/1024_longrid.txt"), what = "double()", quiet = TRUE))
  index_array <- which(latitude >= 46.8485 & latitude <= 46.9704 & longitude >= -91.1363 & longitude <= -90.9392)
}
for (w in winters) {
  zip <- tempfile(fileext = ".zip")
  download.file(paste0("https://www.glerl.noaa.gov/data/ice/glicd/grids/grid", w, ".zip"), zip, quiet = TRUE, mode = "wb")
  files <- grep("\\.ct$", unzip(zip, list = TRUE)$Name, value = TRUE)
  rows <- map_dfr(files, function(f) {
    vals <- scan(unz(zip, f), what = "double()", skip = 7, quiet = TRUE)[index_array]
    vals <- as.numeric(vals)
    vals <- vals[!is.na(vals) & vals >= 0]  # drop land (-1) and no-data (-99 / -9999)
    d <- ymd(sub("^.*g([0-9]{8})\\.ct$", "\\1", f))
    year(d) <- w                                           # as in IceCoverDataDriver.R
    dec1 <- if (month(d) > 9) make_date(w, 12, 1) else make_date(w - 1, 12, 1)
    tibble(DaysfromDecemberFirst = 100 + as.numeric(d - dec1), month = month(d), day = day(d),
           year = w, IceCover = mean(vals))
  })
  unlink(zip)
  write.table(rows, ice_file, sep = ",", col.names = FALSE, row.names = FALSE, append = TRUE,
              eol = eol_of(ice_file))
  message(sprintf("dailyIceCover.csv                    added winter %d (%d days)", w, nrow(rows)))
}
if (!length(winters)) message("dailyIceCover.csv                    up to date (last winter ", max(have), ")")
