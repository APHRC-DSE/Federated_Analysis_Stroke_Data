
# ============================================================
# KIU OMOP CDM v5.4 ETL PIPELINE
# 02_main_database.R
#
# Execution modes:
#   full   - Execute all database deployment stages
#   resume - Resume from a specified stage
# ============================================================


# ------------------------------------------------------------
# 1. Initialize configuration
# ------------------------------------------------------------
source("00_run_config.R")
source("aa_config/database_settings.R")
source("aa_config/database_dependencies.R")
source("aa_config/database_helpers.R")


# ------------------------------------------------------------
# 2. Configure execution mode
# ------------------------------------------------------------

execution_mode <- Sys.getenv(
  "KIU_EXECUTION_MODE",
  "full"
)

resume_from <- Sys.getenv(
  "KIU_RESUME_FROM",
  "load_vocabularies"
)

stopifnot(
  execution_mode %in% c("full", "resume")
)


# ------------------------------------------------------------
# 3. Define pipeline execution stages
# ------------------------------------------------------------

pipeline <- c(
  
  login =
    "01_database_config/01_login.R",
  
  create_database =
    "01_database_config/02_create_database.R",
  
  connect_database =
    "01_database_config/03_connect_and_schemas.R",
  
  generate_ddl =
    "02_omop_setup/01_generate_ddl.R",
  
  create_cdm =
    "02_omop_setup/02_create_cdm.R",
  
  prepare_vocabularies =
    "02_omop_setup/02a_prepare_vocabularies.R",
  
  validate_vocabularies =
    "02_omop_setup/03a_validate_vocabularies.R",
  
  load_vocabularies =
    "02_omop_setup/03_load_vocabularies.R",
  
  verify_concepts =
    "02_omop_setup/04_verify_concepts.R",
  
  read_outputs =
    "07_database_loading/01_read_outputs.R",
  
  validate_target =
    "07_database_loading/02_validate_target.R",
  
  load_tables =
    "07_database_loading/03_load_tables.R",
  
  verify_load =
    "07_database_loading/04_verify_load.R"
  
)


# ------------------------------------------------------------
# 4. Verify all pipeline scripts exist
# ------------------------------------------------------------

missing_scripts <- pipeline[
  !file.exists(
    file.path("ab_internal", pipeline)
  )
]

if (length(missing_scripts) > 0L) {
  
  stop(
    paste(
      "Missing pipeline scripts:",
      paste(missing_scripts, collapse = ", ")
    ),
    call. = FALSE
  )
}


# ------------------------------------------------------------
# 5. Select execution stages
# ------------------------------------------------------------

if (execution_mode == "full") {
  
  selected_pipeline <- pipeline
  
} else {
  
  if (!resume_from %in% names(pipeline)) {
    
    stop(
      paste("Invalid resume stage:", resume_from),
      call. = FALSE
    )
  }
  
  # Resume mode requires an existing database connection
  # and the state created by earlier pipeline stages.
  
  if (
    !exists("kiu_con") ||
    !DBI::dbIsValid(kiu_con)
  ) {
    
    stop(
      paste(
        "No active database connection.",
        "Use full execution mode."
      ),
      call. = FALSE
    )
  }
  
  start_position <- match(
    resume_from,
    names(pipeline)
  )
  
  selected_pipeline <- pipeline[
    seq.int(start_position, length(pipeline))
  ]
  
  if (
    resume_from == "load_vocabularies" &&
    (
      !exists("prepared_dir") ||
      !dir.exists(prepared_dir)
    )
  ) {
    
    stop(
      paste(
        "Prepared vocabulary directory unavailable.",
        "Run full execution mode."
      ),
      call. = FALSE
    )
  }
}


# ------------------------------------------------------------
# 6. Initialize execution report
# ------------------------------------------------------------

execution_report <- data.frame(
  
  stage = names(selected_pipeline),
  
  script = unname(selected_pipeline),
  
  status = "Pending",
  
  duration_seconds = NA_real_,
  
  error = NA_character_,
  
  stringsAsFactors = FALSE
  
)

report_path <- file.path(
  db_report_dir,
  "database_execution_report.csv"
)


# ------------------------------------------------------------
# 7. Display execution plan
# ------------------------------------------------------------

message("==============================================")
message("KIU OMOP DATABASE DEPLOYMENT")
message("==============================================")
message("Execution mode: ", execution_mode)
message("Number of stages: ", length(selected_pipeline))

print(execution_report[, c("stage", "status")])


# ------------------------------------------------------------
# 8. Execute selected pipeline stages
# ------------------------------------------------------------

for (i in seq_along(selected_pipeline)) {
  
  stage <- names(selected_pipeline)[i]
  
  script <- file.path(
    "ab_internal",
    selected_pipeline[[i]]
  )
  
  start_time <- Sys.time()
  
  message("")
  message("----------------------------------------------")
  message("Stage ", i, " of ", length(selected_pipeline))
  message("Running: ", stage)
  message("Script: ", script)
  message("----------------------------------------------")
  
  execution_report$status[i] <- "Running"
  
  write.csv(
    execution_report,
    report_path,
    row.names = FALSE
  )
  
  tryCatch({
    
    source(script, local = FALSE)
    
    execution_report$status[i] <- "Success"
    
  }, error = function(e) {
    
    execution_report$status[i] <- "Failed"
    
    execution_report$error[i] <- conditionMessage(e)
    
    execution_report$duration_seconds[i] <- as.numeric(
      difftime(
        Sys.time(),
        start_time,
        units = "secs"
      )
    )
    
    write.csv(
      execution_report,
      report_path,
      row.names = FALSE
    )
    
    message("FAILED STAGE: ", stage)
    
    stop(
      conditionMessage(e),
      call. = FALSE
    )
    
  })
  
  execution_report$duration_seconds[i] <- as.numeric(
    difftime(
      Sys.time(),
      start_time,
      units = "secs"
    )
  )
  
  write.csv(
    execution_report,
    report_path,
    row.names = FALSE
  )
  
  message("SUCCESS: ", stage)
}


# ------------------------------------------------------------
# 9. Final execution summary
# ------------------------------------------------------------

message("")
message("==============================================")
message("DATABASE DEPLOYMENT SUMMARY")
message("==============================================")

print(
  execution_report[
    ,
    c("stage", "status", "duration_seconds")
  ]
)

message(
  "Total execution time (minutes): ",
  round(
    sum(execution_report$duration_seconds) / 60,
    2
  )
)

message("Execution report: ", report_path)

# Remove temporary replacement authorization.
Sys.unsetenv("KIU_REPLACE_VOCABULARY")

# Restore default execution mode for subsequent runs.
Sys.unsetenv("KIU_EXECUTION_MODE")
Sys.unsetenv("KIU_RESUME_FROM")

message("==============================================")
message("SUCCESS: Database deployment complete.")
message("Run 03_main_quality.R next.")
message("==============================================")
