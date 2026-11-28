#----------------------------------------------------------------------------------------------
# APIM FORECAST
#----------------------------------------------------------------------------------------------
# Runs the published models as forecasts:
#   - Cox model (ice onset, CoxModel.R "coxfit3"):   dec.airTemp, sep.epo, aug.AMO, dec.OLR, nov.ao
#   - Beta model (seasonal max, BetaModel.R "beta.expert"): aug.waterTmp, sep.epo
# For each winter W it fits on all observed winters before W and predicts W, so every number
# is a true out-of-sample forecast. It does this for every winter after the paper (2023 on)
# that has ice observations (hindcasts, compared with what happened), and for the coming
# winter when its predictors are out (the Beta model in ~October, the Cox model in ~January).
#
# It reuses the paper's code for the data: ProcessApostleIslandsIceCoverData.R (onset dates and
# seasonal maxima) and GatherTeleconnectionsAndLocalData.R (the Aug-Dec predictor table).
#
#   Rscript Forecast/update_data.R && Rscript Forecast/forecast.R     (from the project folder)
#
# Writes Forecast/output/: forecast.json (coming winter), hindcast.csv (2023 on),
# observed.csv (every winter's onset and maximum), onset_curves.csv (P(onset by date)).
#----------------------------------------------------------------------------------------------

suppressPackageStartupMessages({
  library(tidyverse)
  library(lubridate)
  library(survival)
  library(pec)
  library(betareg)
  library(HDInterval)
  library(jsonlite)
})

# Globals the paper's code segments expect
data_dir <- "Data/"
code_segment_dir <- "Code/CodeSegments/"
first_year <- 1973
paper_last_year <- 2022
out_dir <- "Forecast/output"
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

cox_vars <- c("dec.airTemp", "sep.epo", "aug.AMO", "dec.OLR", "nov.ao")
beta_vars <- c("aug.waterTmp", "sep.epo")
censor_day <- 280 # as in CoxModel.R: winters without onset are censored at day 280

today <- Sys.Date()
# Winter W runs Dec (W-1) to May W. It becomes a "past forecast" on June 15, the day
# update_data.R adds its ice record; until then it is still "this winter".
coming_winter <- year(today) + (today >= make_date(year(today), 6, 15))

#----------------------------------------------------------------------------------------------
# OBSERVED ICE: onset day and seasonal maximum per winter (paper code)
#----------------------------------------------------------------------------------------------
last_obs <- max(read.csv(file.path(data_dir, "dailyIceCover.csv"), header = FALSE)$V4, na.rm = TRUE)
last_year <- last_obs
number_of_years <- last_year - first_year + 1
source(file.path(code_segment_dir, "ProcessApostleIslandsIceCoverData.R"))
observed <- tibble(
  winter = first_year:last_obs,
  onset_day = as.numeric(date_num[seq_along(first_year:last_obs)]), # days after Dec 1, NA = no onset
  max_ice = as.numeric(avg10day.max[seq_along(first_year:last_obs)]) # % (10-day mean)
) %>%
  mutate(onset_date = make_date(winter - 1, 12, 1) + onset_day)

#----------------------------------------------------------------------------------------------
# PREDICTORS: Aug-Dec of year W-1 for each winter W (paper code)
#----------------------------------------------------------------------------------------------
last_year <- max(coming_winter, last_obs)
number_of_years <- last_year - first_year + 1
source(file.path(code_segment_dir, "GatherTeleconnectionsAndLocalData.R"))
tele <- as.data.frame(lapply(tele, as.numeric))
tele[tele <= -99] <- NA # PSL/CPC files mark months that are not out yet with -99.9
tele$winter <- first_year:last_year

#----------------------------------------------------------------------------------------------
# ONE FORECAST
#----------------------------------------------------------------------------------------------
forecast_winter <- function(W) {
  train <- observed %>% filter(winter < W) %>% left_join(tele, by = "winter")
  new <- tele %>% filter(winter == W)
  dec1 <- make_date(W - 1, 12, 1)
  res <- list(winter = W, trained_on = paste0(first_year, "-", max(train$winter)))

  # Cox: when does onset happen, and does it happen at all?
  if (all(!is.na(new[cox_vars]))) {
    time <- ifelse(is.na(train$onset_day), censor_day, train$onset_day)
    status <- as.numeric(!is.na(train$onset_day))
    fit <- coxph(Surv(time, status) ~ ., data = train[cox_vars], x = TRUE)
    sf <- survfit(fit, newdata = new[cox_vars])
    q <- quantile(sf, probs = c(0.1, 0.5), conf.int = FALSE)
    p_no_onset <- as.numeric(predictSurvProb(fit, new[cox_vars], times = censor_day))
    res$cox <- list(
      p_onset = 1 - p_no_onset, # chance of reaching 90% ice cover this winter
      onset_q10_day = as.numeric(q[1]), onset_q10_date = as.character(dec1 + q[1]), # the paper's "date_cox"
      onset_median_date = if (is.na(q[2])) NA else as.character(dec1 + q[2])
    )
    res$curve <- tibble(winter = W, day = sf$time, date = dec1 + sf$time, p_onset_by = 1 - as.numeric(sf$surv))
  }

  # Beta: how much ice at the seasonal peak, and P(no safe ice)?
  if (all(!is.na(new[beta_vars]))) {
    y <- train$max_ice / 100
    y[y >= 1] <- 0.99999 # as in ModelDriver.R
    fit <- betareg(y ~ ., data = cbind(y = y, train[beta_vars]))
    mu <- as.numeric(predict(fit, newdata = new[beta_vars]))
    phi <- fit$coefficients$precision
    a <- mu * phi
    b <- (1 - mu) * phi
    hdi95 <- hdi(qbeta, shape1 = a, shape2 = b)
    hdi50 <- hdi(qbeta, shape1 = a, shape2 = b, credMass = 0.5)
    res$beta <- list(
      max_ice = 100 * mu, max_ice_95 = 100 * as.numeric(hdi95), max_ice_50 = 100 * as.numeric(hdi50),
      p_no_safe_ice = pbeta(0.9, a, b) # chance the 10-day mean never reaches 90%
    )
  }
  res
}

#----------------------------------------------------------------------------------------------
# HINDCASTS (every winter after the paper with observations) AND THE COMING WINTER
#----------------------------------------------------------------------------------------------
hindcast_winters <- if (last_obs > paper_last_year) (paper_last_year + 1):last_obs else integer()
runs <- map(c(hindcast_winters, setdiff(coming_winter, hindcast_winters)), forecast_winter)

flat <- map_dfr(runs, function(r) tibble(
  winter = r$winter, trained_on = r$trained_on,
  p_onset = r$cox$p_onset %||% NA, onset_q10_date = r$cox$onset_q10_date %||% NA,
  onset_median_date = r$cox$onset_median_date %||% NA,
  max_ice = r$beta$max_ice %||% NA, max_ice_lo95 = r$beta$max_ice_95[1] %||% NA,
  max_ice_hi95 = r$beta$max_ice_95[2] %||% NA, p_no_safe_ice = r$beta$p_no_safe_ice %||% NA
))
hindcast <- flat %>%
  filter(winter %in% hindcast_winters) %>%
  left_join(observed %>% select(winter, observed_onset_date = onset_date, observed_max_ice = max_ice), by = "winter")

# Where each predictor stands for the coming winter
needed <- union(cox_vars, beta_vars)
coming <- tele %>% filter(winter == coming_winter)
status <- setNames(lapply(needed, function(v) !is.na(coming[[v]])), needed)
cw <- keep(runs, ~ .x$winter == coming_winter)[[1]]

write_json(list(
  generated = as.character(today), coming_winter = coming_winter, last_observed_winter = last_obs,
  predictors_available = status,
  cox = cw$cox, beta = cw$beta, trained_on = cw$trained_on
), file.path(out_dir, "forecast.json"), auto_unbox = TRUE, digits = 6, pretty = TRUE, na = "null")
write_csv(hindcast, file.path(out_dir, "hindcast.csv"))
write_csv(observed %>% mutate(onset_date = as.character(onset_date)), file.path(out_dir, "observed.csv"))
write_csv(map_dfr(runs, ~ .x$curve %||% tibble()), file.path(out_dir, "onset_curves.csv"))

message("Observed winters: ", first_year, "-", last_obs, "; coming winter: ", coming_winter)
print(as.data.frame(flat), digits = 3)
