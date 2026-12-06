# ============================================================
# KIU STROKE OMOP CDM ETL
# File: aa_config/dependencies.R
# Purpose: Manage optional database dependencies
# ============================================================

# Transformations use base R.
# Install database packages only when explicitly requested.

if (Sys.getenv("KIU_INSTALL_DB_PACKAGES") == "yes") {
  
  # Required database packages
  packages <- c("DBI", "RPostgres")
  
  # Identify packages that are not installed or cannot be loaded
  missing <- packages[
    !vapply(packages, requireNamespace, logical(1), quietly = TRUE)
  ]
  
  # Install missing packages
  if (length(missing)) {
    install.packages(missing, repos = "https://cloud.r-project.org")
  }
  
  # Confirm that all required packages are available
  stopifnot(
    all(vapply(packages, requireNamespace, logical(1), quietly = TRUE))
  )
}