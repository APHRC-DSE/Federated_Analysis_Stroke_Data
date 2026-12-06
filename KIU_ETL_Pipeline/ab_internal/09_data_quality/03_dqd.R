
# ============================================================
# 03_dqd.R
# Execute OMOP CDM Data Quality Dashboard checks
# ============================================================

message("Starting Data Quality Dashboard...")

# Display schema configuration
message("CDM schema: ", quality_cdm_schema)
message("Vocabulary schema: ", quality_vocab_schema)
message("Results schema: ", quality_results_schema)
message("Cohort schema: ", quality_cohort_schema)

# Execute data quality checks
dqd_results <- db_api_call(
  "DataQualityDashboard",
  "executeDqChecks",
  list(
    connectionDetails = quality_connection,
    
    cdmDatabaseSchema = quality_cdm_schema,
    vocabDatabaseSchema = quality_vocab_schema,
    resultsDatabaseSchema = quality_results_schema,
    cohortDatabaseSchema = quality_cohort_schema,
    
    cdmSourceName = "KIU synthetic development",
    cdmVersion = "5.4",
    
    numThreads = 1,
    
    outputFolder = quality_dir,
    outputFile = "kiu_dqd.json",
    
    writeToTable = FALSE,
    verboseMode = TRUE
  )
)

# Verify output file
dqd_output <- file.path(
  quality_dir,
  "kiu_dqd.json"
)

db_assert(
  file.exists(dqd_output),
  "DQD JSON output was not generated."
)

message("DQD execution finished.")
message("Results saved to: ", dqd_output)
message("Review results for failed checks and SQL errors.")
