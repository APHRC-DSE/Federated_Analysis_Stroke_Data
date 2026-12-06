
# ============================================================
# KIU OMOP CDM v5.4 ETL PIPELINE
# DATABASE CONFIGURATION
#
# File: aa_config/database_settings.R
# ============================================================


# ------------------------------------------------------------
# 1. Execution environment
# ------------------------------------------------------------

db_mode <- tolower(
  trimws(
    Sys.getenv("KIU_MODE", "development")
  )
)

# Production deployment requires separate approval
# and removal of development-specific assumptions.

if (!identical(db_mode, "development")) {
  stop(
    "This ETL pipeline is currently approved for development only.",
    call. = FALSE
  )
}


# ------------------------------------------------------------
# 2. PostgreSQL connection settings
# ------------------------------------------------------------

db_name <- Sys.getenv(
  "KIU_DB_NAME",
  "kiu_etl"
)

db_host <- Sys.getenv(
  "KIU_DB_HOST",
  "localhost"
)

db_port <- suppressWarnings(
  as.integer(
    Sys.getenv("KIU_DB_PORT", "5432")
  )
)

db_user <- Sys.getenv(
  "KIU_DB_USER",
  "postgres"
)

# Password is handled separately by:
# ab_internal/01_database_config/01_login.R
#
# Never hardcode database passwords in this file.


# ------------------------------------------------------------
# 3. Validate PostgreSQL settings
# ------------------------------------------------------------

stopifnot(
  nzchar(trimws(db_name)),
  nzchar(trimws(db_host)),
  nzchar(trimws(db_user)),
  !is.na(db_port),
  db_port >= 1L,
  db_port <= 65535L
)


# ------------------------------------------------------------
# 4. OMOP CDM configuration
# ------------------------------------------------------------

db_cdm_version <- "5.4"

db_cdm_schema <- "cdm"

db_results_schema <- "results"

db_staging_schema <- "staging"

db_audit_schema <- "audit"

db_schemas <- c(
  db_cdm_schema,
  db_results_schema,
  db_staging_schema,
  db_audit_schema
)


# ------------------------------------------------------------
# 5. Project directories
# ------------------------------------------------------------

db_vocab_dir <- Sys.getenv(
  "KIU_VOCAB_DIR",
  "ac_data/vocabulary"
)

db_output_dir <- Sys.getenv(
  "KIU_OUTPUT_DIR",
  "ac_data/processed"
)

db_mapping_dir <- Sys.getenv(
  "KIU_MAPPING_DIR",
  "ac_data/mappings"
)

db_report_dir <- Sys.getenv(
  "KIU_REPORT_DIR",
  "ac_data/reports/database"
)

db_sql_dir <- Sys.getenv(
  "KIU_SQL_DIR",
  "ac_data/sql/omop54"
)

db_prepared_vocab_dir <- Sys.getenv(
  "KIU_PREPARED_VOCAB_DIR",
  "ac_data/vocabulary_prepared"
)


# ------------------------------------------------------------
# 6. Vocabulary installation and replacement policy
# ------------------------------------------------------------

# Supported policies:
#
# retain:
#   Install vocabularies into a fresh database.
#   Retain an existing matching vocabulary package.
#   Do not replace an existing different package.
#
# replace_if_empty:
#   Install vocabularies into a fresh database.
#   Retain an existing matching vocabulary package.
#   Replace outdated or untracked vocabularies only
#   when clinical tables are empty.
#
# The development pipeline defaults to replace_if_empty.
#
# Production vocabulary replacement must be handled
# through a separately approved migration process.

db_vocab_policy <- tolower(
  trimws(
    Sys.getenv(
      "KIU_VOCAB_POLICY",
      "replace_if_empty"
    )
  )
)

allowed_vocab_policies <- c(
  "retain",
  "replace_if_empty"
)

if (!db_vocab_policy %in% allowed_vocab_policies) {
  stop(
    paste(
      "Invalid vocabulary installation policy:",
      db_vocab_policy,
      "\nAllowed policies:",
      paste(
        allowed_vocab_policies,
        collapse = ", "
      )
    ),
    call. = FALSE
  )
}


# ------------------------------------------------------------
# 7. Vocabulary replacement authorization
# ------------------------------------------------------------

# Derive authorization from the configured policy.
#
# Authorization does not bypass the clinical-data
# protection checks in 03_load_vocabularies.R.

db_replace_vocab_authorized <- identical(
  db_vocab_policy,
  "replace_if_empty"
) && identical(
  db_mode,
  "development"
)

# Maintain compatibility with existing pipeline scripts.

db_replace_vocab <- if (
  db_replace_vocab_authorized
) {
  "YES"
} else {
  "NO"
}

# Synchronize the legacy environment variable.
#
# This allows the existing vocabulary loading script
# to continue working without requiring manual
# Sys.setenv() commands in the RStudio console.

Sys.setenv(
  KIU_REPLACE_VOCABULARY = db_replace_vocab
)

# Verify authorization consistency.

if (
  !identical(
    Sys.getenv("KIU_REPLACE_VOCABULARY"),
    db_replace_vocab
  )
) {
  stop(
    "Vocabulary replacement authorization could not be initialized.",
    call. = FALSE
  )
}


# ------------------------------------------------------------
# 8. CPT4 configuration
# ------------------------------------------------------------

# CPT4 processing is determined automatically by:
# ab_internal/02_omop_setup/02a_prepare_vocabularies.R
#
# If CPT4 is not included in the Athena package:
#   - Java processing is skipped.
#   - UMLS authentication is not required.
#
# If CPT4 is included but has not been processed:
#   - An authorized UMLS API key is required.
#
# Never hardcode the API key into this file.

db_umls_key_available <- nzchar(
  trimws(
    Sys.getenv(
      "UMLS_API_KEY",
      unset = ""
    )
  )
)


# ------------------------------------------------------------
# 9. Create required working directories
# ------------------------------------------------------------

working_directories <- unique(
  c(
    db_report_dir,
    db_sql_dir,
    db_prepared_vocab_dir
  )
)

for (directory in working_directories) {
  
  if (!dir.exists(directory)) {
    
    dir.create(
      directory,
      recursive = TRUE,
      showWarnings = FALSE
    )
  }
  
  if (!dir.exists(directory)) {
    
    stop(
      paste(
        "Unable to create required directory:",
        directory
      ),
      call. = FALSE
    )
  }
}


# ------------------------------------------------------------
# 10. Display configuration summary
# ------------------------------------------------------------

message("")
message("==============================================")
message("KIU OMOP CDM DATABASE CONFIGURATION")
message("==============================================")

message("Execution mode: ", db_mode)

message("Database name: ", db_name)

message("Database host: ", db_host)

message("Database port: ", db_port)

message("Database user: ", db_user)

message("OMOP CDM version: ", db_cdm_version)

message("CDM schema: ", db_cdm_schema)

message("Results schema: ", db_results_schema)

message("Staging schema: ", db_staging_schema)

message("Audit schema: ", db_audit_schema)

message("Vocabulary directory: ", db_vocab_dir)

message(
  "Prepared vocabulary directory: ",
  db_prepared_vocab_dir
)

message(
  "Clinical output directory: ",
  db_output_dir
)

message("Mapping directory: ", db_mapping_dir)

message("Report directory: ", db_report_dir)

message("SQL directory: ", db_sql_dir)

message(
  "Vocabulary installation policy: ",
  db_vocab_policy
)

message(
  "Vocabulary replacement authorized: ",
  db_replace_vocab_authorized
)

message(
  "Vocabulary replacement environment flag: ",
  Sys.getenv("KIU_REPLACE_VOCABULARY")
)

message(
  "Clinical data protection: Required"
)

message(
  "UMLS API key configured: ",
  ifelse(
    db_umls_key_available,
    "YES",
    "NO"
  )
)

message(
  "CPT4 processing: Automatic detection"
)

message("==============================================")
message("SUCCESS: Database configuration initialized.")
message("==============================================")
message("")
