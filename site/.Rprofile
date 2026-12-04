# Quarto runs R inside site/; use the project's renv library one folder up.
local({
  owd <- setwd("..")
  on.exit(setwd(owd))
  if (file.exists("renv/activate.R")) source("renv/activate.R")
})
