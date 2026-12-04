#----------------------------------------------------------------------------------------------
# PAPER FIGURES, UPDATED
#----------------------------------------------------------------------------------------------
# Runs the paper's own Code/ModelDriver.R (and its Code/PlotCode/ scripts) with data through the
# latest observed winter, in a scratch copy of the project so the committed Plots/ folder is
# left alone, then converts the manuscript figures to PNG for the website (site/figures/).
#
#   Rscript Forecast/figures.R        (from the project folder; needs pdftoppm from poppler-utils)
#----------------------------------------------------------------------------------------------

last_obs <- max(read.csv("Data/dailyIceCover.csv", header = FALSE)$V4, na.rm = TRUE)
figures <- c("yearly_ice_cover", "ice_onset", "param_summ", "yearly_cox_beta_obs",
             "validation_stepwise", "ice_onset_model_summary")

project <- getwd()
scratch <- file.path(tempdir(), "apim")
dir.create(scratch, recursive = TRUE)
for (d in c("Code", "Data", "Plots")) file.copy(d, scratch, recursive = TRUE)
# Remove the published PDFs from the copy, so a figure the code fails to make can never be
# replaced by the old 2022 version without anyone noticing.
unlink(list.files(file.path(scratch, "Plots"), "\\.pdf$", recursive = TRUE, full.names = TRUE))

Sys.setenv(APIM_LAST_YEAR = last_obs)
setwd(scratch)
source("Code/ModelDriver.R") # global env: its code segments expect that
setwd(project)

out <- "site/figures"
dir.create(out, showWarnings = FALSE)
for (f in figures) {
  pdf <- file.path(scratch, "Plots", paste0(f, ".pdf"))
  if (!file.exists(pdf)) stop("ModelDriver.R did not make ", pdf)
  pages <- as.integer(sub(".*:\\s*", "", grep("^Pages:", system2("pdfinfo", shQuote(pdf), stdout = TRUE), value = TRUE)))
  if (pages != 1) stop(pdf, " has ", pages, " pages; the website shows only one")
  system2("pdftoppm", c("-png", "-r", "110", "-singlefile", shQuote(pdf), shQuote(file.path(out, f))))
}
writeLines(as.character(last_obs), file.path(out, "through.txt"))
message("Paper figures regenerated with data through winter ", last_obs, " -> ", out)
