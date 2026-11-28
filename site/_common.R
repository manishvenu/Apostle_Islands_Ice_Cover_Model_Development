# Shared by the pages: load the model outputs written by Forecast/forecast.R.
suppressPackageStartupMessages({
  library(tidyverse)
  library(jsonlite)
})
out <- "../Forecast/output"
fc <- read_json(file.path(out, "forecast.json"))
hindcast <- read_csv(file.path(out, "hindcast.csv"), show_col_types = FALSE)
observed <- read_csv(file.path(out, "observed.csv"), show_col_types = FALSE)
curves <- read_csv(file.path(out, "onset_curves.csv"), show_col_types = FALSE)

pct <- function(x, digits = 0) ifelse(is.na(x), "–", paste0(formatC(100 * x, format = "f", digits = digits), "%"))
day_month <- function(d) ifelse(is.na(d), "–", format(as.Date(d), "%b %-d"))
winter_label <- function(w) paste0(w - 1, "–", substr(w, 3, 4))
theme_set(theme_minimal(base_size = 13))
