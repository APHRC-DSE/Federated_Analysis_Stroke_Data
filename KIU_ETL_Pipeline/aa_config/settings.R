# ============================================================
# KIU STROKE OMOP CDM ETL
# File: aa_config/settings.R
# Purpose: Configure execution mode and data directories
# ============================================================


# 1. EXECUTION MODE -------------------------------------------

# Default to development mode unless explicitly configured
mode <- Sys.getenv("KIU_MODE", "development")


# 2. DATA DIRECTORIES -----------------------------------------

# Directory containing prepared source datasets
source_dir <- Sys.getenv("KIU_SOURCE_DIR", "ac_data/synthetic")

# Directory for generated OMOP tables
output_dir <- Sys.getenv("KIU_OUTPUT_DIR", "ac_data/processed")


# 3. CONFIGURATION VALIDATION ---------------------------------

# Only development and production modes are supported
stopifnot(mode %in% c("development", "production"))


# 4. PRODUCTION SAFEGUARDS ------------------------------------

if (mode == "production") {
  
  # Require explicit directories and prohibit synthetic input
  stopifnot(
    nzchar(Sys.getenv("KIU_SOURCE_DIR")),
    nzchar(Sys.getenv("KIU_OUTPUT_DIR")),
    !grepl("synthetic", source_dir, ignore.case = TRUE)
  )
  
  # Require approval before processing production data
  if (Sys.getenv("KIU_APPROVED") != "yes") {
    stop("Production requires local mapping and vocabulary approval")
  }
}