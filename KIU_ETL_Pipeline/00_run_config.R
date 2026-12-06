# ============================================================
# KIU STROKE OMOP CDM ETL
# File: 00_run_config.R
# Purpose: Central user configuration
# ============================================================

# 1. EXECUTION MODE -------------------------------------------

run_mode <- "development"  # development or production
approved <- "no"           # yes only after production approval

stopifnot(run_mode %in% c("development", "production"))


# 2. DATA DIRECTORIES -----------------------------------------

source_path <- if (run_mode == "development") {
  "ac_data/synthetic"
} else {
  "ac_data/production"
}

output_path <- if (run_mode == "development") {
  "ac_data/processed"
} else {
  "ac_data/processed_production"
}


# 3. DATABASE CONFIGURATION -----------------------------------

database_name <- if (run_mode == "development") {
  "kiu_etl"
} else {
  "kiu_etl_prod"
}

database_host <- "localhost"
database_port <- "5432"
database_user <- "postgres"


# 4. APPLY CONFIGURATION --------------------------------------

Sys.setenv(
  KIU_MODE = run_mode,
  KIU_APPROVED = approved,
  KIU_SOURCE_DIR = source_path,
  KIU_OUTPUT_DIR = output_path,
  KIU_DB_NAME = database_name,
  KIU_DB_HOST = database_host,
  KIU_DB_PORT = database_port,
  KIU_DB_USER = database_user,
  KIU_VOCAB_DIR = "ac_data/vocabulary"
)

message("Execution mode: ", run_mode)
message("Source directory: ", source_path)
message("Output directory: ", output_path)
message("Target database: ", database_name)