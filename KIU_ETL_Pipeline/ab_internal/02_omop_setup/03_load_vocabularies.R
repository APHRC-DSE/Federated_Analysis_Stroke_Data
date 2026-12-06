
# ============================================================
# KIU OMOP CDM v5.4 ETL PIPELINE
# VOCABULARY INSTALLATION AND REPLACEMENT
#
# File: ab_internal/02_omop_setup/03_load_vocabularies.R
# ============================================================


# ------------------------------------------------------------
# 1. Initialize vocabulary installation
# ------------------------------------------------------------

message("")
message("==============================================")
message("OMOP VOCABULARY INSTALLATION")
message("==============================================")

db_assert(
  exists("kiu_con") && DBI::dbIsValid(kiu_con),
  "No active PostgreSQL connection."
)

db_assert(
  exists("prepared_dir") && dir.exists(prepared_dir),
  "Prepared vocabulary directory is unavailable."
)

db_assert(
  exists("package_id") &&
    length(package_id) == 1L &&
    !is.na(package_id) &&
    nzchar(package_id),
  "Vocabulary package identifier is unavailable."
)

db_assert(
  exists("db_vocab_policy"),
  "Vocabulary installation policy is not configured."
)

db_assert(
  exists("db_replace_vocab_authorized"),
  "Vocabulary replacement authorization is not configured."
)

db_assert(
  exists("validate_vocabularies", mode = "function"),
  "Vocabulary integrity validation function is unavailable."
)

message("Package ID: ", package_id)
message("Prepared directory: ", prepared_dir)
message("Installation policy: ", db_vocab_policy)
message(
  "Replacement authorized: ",
  db_replace_vocab_authorized
)


# ------------------------------------------------------------
# 2. Identify required Athena vocabulary files
# ------------------------------------------------------------

paths <- file.path(
  prepared_dir,
  paste0(toupper(db_vocab_tables), ".csv")
)

names(paths) <- db_vocab_tables

missing_files <- paths[!file.exists(paths)]

db_assert(
  length(missing_files) == 0L,
  paste(
    "Missing required Athena files:",
    paste(missing_files, collapse = ", ")
  )
)

message("SUCCESS: Required vocabulary files found.")


# ------------------------------------------------------------
# 3. Validate vocabulary file headers
# ------------------------------------------------------------

vocabulary_headers <- setNames(
  vector("list", length(db_vocab_tables)),
  db_vocab_tables
)

for (table_name in db_vocab_tables) {
  
  first_line <- readLines(
    paths[[table_name]],
    n = 1L,
    warn = FALSE,
    encoding = "UTF-8"
  )
  
  db_assert(
    length(first_line) == 1L,
    paste("Empty vocabulary file:", table_name)
  )
  
  header <- strsplit(
    first_line,
    "\t",
    fixed = TRUE
  )[[1]]
  
  header <- tolower(
    sub("^\ufeff", "", header)
  )
  
  target_columns <- db_columns(
    table_name
  )$column_name
  
  db_assert(
    length(target_columns) > 0L,
    paste("Missing target vocabulary table:", table_name)
  )
  
  db_assert(
    !anyDuplicated(header) &&
      length(header) == length(target_columns) &&
      setequal(header, target_columns),
    paste("Athena header mismatch:", table_name)
  )
  
  vocabulary_headers[[table_name]] <- header
}

message("SUCCESS: Vocabulary file headers validated.")


# ------------------------------------------------------------
# 4. Initialize vocabulary installation tracking
# ------------------------------------------------------------

DBI::dbExecute(
  kiu_con,
  "
  CREATE TABLE IF NOT EXISTS audit.kiu_vocabulary_install (
    package_id TEXT PRIMARY KEY,
    installed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
  )
  "
)

manifest <- file.path(
  db_report_dir,
  "installed_vocabulary.rds"
)

counts <- vapply(
  db_vocab_tables,
  db_count,
  numeric(1)
)

installed <- DBI::dbGetQuery(
  kiu_con,
  "
  SELECT package_id
  FROM audit.kiu_vocabulary_install
  "
)$package_id

message("")
message("Existing vocabulary record counts:")

print(
  data.frame(
    table = names(counts),
    records = unname(counts)
  ),
  row.names = FALSE
)


# ------------------------------------------------------------
# 5. Determine installation status
# ------------------------------------------------------------

same_package <- (
  length(installed) == 1L &&
    identical(
      as.character(installed[[1]]),
      as.character(package_id)
    )
)

# Some vocabulary tables can legitimately be empty.
# Do not require every vocabulary table to contain rows.

core_vocab_tables <- c(
  "concept",
  "vocabulary",
  "domain",
  "concept_class",
  "relationship"
)

db_assert(
  all(core_vocab_tables %in% names(counts)),
  "Core vocabulary tables are missing from configuration."
)

core_vocab_available <- all(
  counts[core_vocab_tables] > 0
)

vocabulary_exists <- any(counts > 0)

if (same_package && core_vocab_available) {
  
  installation_action <- "retain"
  
} else if (!vocabulary_exists) {
  
  installation_action <- "install"
  
} else {
  
  installation_action <- "replace"
}

message("")
message("Vocabulary installation action: ",
        installation_action)


# ------------------------------------------------------------
# 6. Retain matching vocabulary package
# ------------------------------------------------------------

if (identical(installation_action, "retain")) {
  
  message(
    "Matching vocabulary package already installed."
  )
  
  message("Validating existing vocabulary integrity...")
  
  validate_vocabularies()
  
  reconciliation <- data.frame(
    table = names(counts),
    source = NA_real_,
    database = unname(counts),
    action = "retained",
    stringsAsFactors = FALSE
  )
  
  message(
    "SUCCESS: Existing vocabulary package retained."
  )
  
} else {
  
  
  # ----------------------------------------------------------
  # 7. Check replacement authorization
  # ----------------------------------------------------------
  
  if (identical(installation_action, "replace")) {
    
    db_assert(
      identical(db_mode, "development") &&
        identical(db_vocab_policy, "replace_if_empty") &&
        isTRUE(db_replace_vocab_authorized),
      paste(
        "Vocabulary replacement is not authorized.",
        "Review the policy in database_settings.R."
      )
    )
    
    message(
      "SUCCESS: Vocabulary replacement authorized",
      " by development configuration."
    )
  }
  
  
  # ----------------------------------------------------------
  # 8. Protect existing clinical data
  # ----------------------------------------------------------
  
  # Check every non-vocabulary base table in the CDM schema,
  # including clinical tables outside the current ETL scope.
  
  clinical_tables <- DBI::dbGetQuery(
    kiu_con,
    "
    SELECT table_name
    FROM information_schema.tables
    WHERE table_schema = 'cdm'
      AND table_type = 'BASE TABLE'
    "
  )$table_name
  
  clinical_tables <- setdiff(
    clinical_tables,
    db_vocab_tables
  )
  
  db_assert(
    all(db_tables %in% clinical_tables),
    "One or more configured clinical tables are missing."
  )
  
  
  # ----------------------------------------------------------
  # 9. Transactional vocabulary installation
  # ----------------------------------------------------------
  
  reconciliation <- DBI::dbWithTransaction(
    kiu_con,
    {
      
      # Prevent concurrent changes during replacement.
      # Locks are released automatically at transaction end.
      
      protected_tables <- sort(
        unique(
          c(clinical_tables, db_vocab_tables)
        )
      )
      
      quoted_tables <- vapply(
        protected_tables,
        function(table_name) {
          
          as.character(
            DBI::dbQuoteIdentifier(
              kiu_con,
              db_ident(table_name)
            )
          )
        },
        character(1)
      )
      
      DBI::dbExecute(
        kiu_con,
        paste(
          "LOCK TABLE",
          paste(quoted_tables, collapse = ", "),
          "IN SHARE ROW EXCLUSIVE MODE"
        )
      )
      
      # Recheck clinical data after obtaining locks.
      
      populated_tables <- clinical_tables[
        vapply(
          clinical_tables,
          function(table_name) {
            
            quoted_table <- DBI::dbQuoteIdentifier(
              kiu_con,
              db_ident(table_name)
            )
            
            DBI::dbGetQuery(
              kiu_con,
              paste0(
                "SELECT EXISTS (SELECT 1 FROM ",
                quoted_table,
                ") AS populated"
              )
            )$populated[[1]]
          },
          logical(1)
        )
      ]
      
      db_assert(
        length(populated_tables) == 0L,
        paste(
          "Clinical tables contain records.",
          "Vocabulary installation or replacement stopped.",
          "Populated tables:",
          paste(populated_tables, collapse = ", ")
        )
      )
      
      message(
        "SUCCESS: All clinical tables are empty."
      )
      
      # Ensure another installation did not change the
      # database while this process was waiting for locks.
      
      current_installed <- DBI::dbGetQuery(
        kiu_con,
        "
        SELECT package_id
        FROM audit.kiu_vocabulary_install
        "
      )$package_id
      
      current_counts <- vapply(
        db_vocab_tables,
        db_count,
        numeric(1)
      )
      
      db_assert(
        identical(current_installed, installed) &&
          identical(current_counts, counts),
        "Vocabulary state changed. Restart database deployment."
      )
      
      
      # ------------------------------------------------------
      # 10. Remove previous vocabulary records if necessary
      # ------------------------------------------------------
      
      if (identical(installation_action, "replace")) {
        
        message(
          "Removing existing vocabulary records..."
        )
        
        quoted_vocab_tables <- vapply(
          db_vocab_tables,
          function(table_name) {
            
            as.character(
              DBI::dbQuoteIdentifier(
                kiu_con,
                db_ident(table_name)
              )
            )
          },
          character(1)
        )
        
        truncate_sql <- paste(
          "TRUNCATE TABLE",
          paste(
            quoted_vocab_tables,
            collapse = ", "
          )
        )
        
        # Do not use CASCADE.
        # Existing external dependencies must be respected.
        
        DBI::dbExecute(
          kiu_con,
          truncate_sql
        )
        
        message(
          "SUCCESS: Previous vocabulary records removed."
        )
      }
      
      
      # ------------------------------------------------------
      # 11. Import Athena vocabulary tables
      # ------------------------------------------------------
      
      reconciliation_rows <- vector(
        "list",
        length(db_vocab_tables)
      )
      
      chunk_size <- 50000L
      
      for (i in seq_along(db_vocab_tables)) {
        
        table_name <- db_vocab_tables[[i]]
        
        file_path <- paths[[table_name]]
        
        header <- vocabulary_headers[[table_name]]
        
        message("")
        message("------------------------------------------")
        message("Loading vocabulary table: ", table_name)
        message("Table ", i, " of ", length(db_vocab_tables))
        message("------------------------------------------")
        
        start_time <- Sys.time()
        
        n <- 0
        
        chunk_number <- 0L
        
        con_file <- file(
          file_path,
          open = "rt",
          encoding = "UTF-8"
        )
        
        tryCatch({
          
          # Skip the header row.
          
          readLines(
            con_file,
            n = 1L,
            warn = FALSE
          )
          
          repeat {
            
            lines <- readLines(
              con_file,
              n = chunk_size,
              warn = FALSE
            )
            
            if (!length(lines)) {
              break
            }
            
            chunk <- read.delim(
              text = paste(lines, collapse = "\n"),
              header = FALSE,
              col.names = header,
              colClasses = "character",
              quote = "",
              comment.char = "",
              na.strings = "",
              check.names = FALSE,
              fill = FALSE,
              blank.lines.skip = FALSE,
              row.names = NULL
            )
            
            db_assert(
              nrow(chunk) == length(lines) &&
                identical(names(chunk), header),
              paste(
                "Vocabulary parsing mismatch:",
                table_name
              )
            )
            
            inserted <- DBI::dbAppendTable(
              kiu_con,
              db_ident(table_name),
              chunk
            )
            
            db_assert(
              inserted == nrow(chunk),
              paste(
                "Vocabulary insertion mismatch:",
                table_name
              )
            )
            
            n <- n + nrow(chunk)
            
            chunk_number <- chunk_number + 1L
            
            if (chunk_number %% 20L == 0L) {
              
              message(
                table_name,
                ": ",
                format(n, big.mark = ","),
                " records imported"
              )
            }
            
          }
          
        }, finally = {
          
          close(con_file)
          
        })
        
        
        # ----------------------------------------------------
        # 12. Reconcile imported record counts
        # ----------------------------------------------------
        
        actual <- db_count(table_name)
        
        db_assert(
          actual == n,
          paste(
            "Vocabulary count mismatch:",
            table_name,
            "Expected:", n,
            "Actual:", actual
          )
        )
        
        duration <- as.numeric(
          difftime(
            Sys.time(),
            start_time,
            units = "secs"
          )
        )
        
        reconciliation_rows[[i]] <- data.frame(
          table = table_name,
          source = n,
          database = actual,
          action = installation_action,
          duration_seconds = duration,
          stringsAsFactors = FALSE
        )
        
        message(
          "SUCCESS: ",
          table_name,
          " - ",
          format(actual, big.mark = ","),
          " records"
        )
      }
      
      
      # ------------------------------------------------------
      # 13. Validate imported vocabulary integrity
      # ------------------------------------------------------
      
      message("")
      message("Validating imported vocabulary integrity...")
      
      validate_vocabularies()
      
      message(
        "SUCCESS: Imported vocabulary integrity validated."
      )
      
      
      # ------------------------------------------------------
      # 14. Register successfully installed package
      # ------------------------------------------------------
      
      DBI::dbExecute(
        kiu_con,
        "
        DELETE FROM audit.kiu_vocabulary_install
        "
      )
      
      DBI::dbExecute(
        kiu_con,
        "
        INSERT INTO audit.kiu_vocabulary_install (
          package_id
        )
        VALUES ($1)
        ",
        params = list(
          as.character(package_id)
        )
      )
      
      # Return reconciliation results.
      # Database changes are committed only if all preceding
      # operations complete successfully.
      
      do.call(
        rbind,
        reconciliation_rows
      )
    }
  )
  
  message("")
  message(
    "SUCCESS: Vocabulary installation transaction committed."
  )
}


# ------------------------------------------------------------
# 15. Verify final installation state
# ------------------------------------------------------------

final_counts <- vapply(
  db_vocab_tables,
  db_count,
  numeric(1)
)

final_installation <- DBI::dbGetQuery(
  kiu_con,
  "
  SELECT package_id, installed_at
  FROM audit.kiu_vocabulary_install
  "
)

db_assert(
  nrow(final_installation) == 1L &&
    identical(
      as.character(final_installation$package_id[[1]]),
      as.character(package_id)
    ),
  "Installed vocabulary package tracking mismatch."
)

db_assert(
  all(final_counts[core_vocab_tables] > 0),
  "One or more core vocabulary tables are empty."
)

db_assert(
  all(
    reconciliation$database ==
      unname(final_counts[reconciliation$table])
  ),
  "Final vocabulary record reconciliation failed."
)


# ------------------------------------------------------------
# 16. Export vocabulary installation reports
# ------------------------------------------------------------

write.csv(
  reconciliation,
  file.path(
    db_report_dir,
    "vocabulary_counts.csv"
  ),
  row.names = FALSE
)

vocabulary_versions <- DBI::dbGetQuery(
  kiu_con,
  "
  SELECT
    vocabulary_id,
    vocabulary_version
  FROM cdm.vocabulary
  ORDER BY vocabulary_id
  "
)

write.csv(
  vocabulary_versions,
  file.path(
    db_report_dir,
    "vocabulary_versions.csv"
  ),
  row.names = FALSE
)

installation_summary <- data.frame(
  package_id = as.character(package_id),
  database = db_name,
  cdm_version = db_cdm_version,
  installation_policy = db_vocab_policy,
  installation_action = installation_action,
  replacement_authorized = db_replace_vocab_authorized,
  total_vocabulary_records = sum(final_counts),
  concept_records = unname(final_counts["concept"]),
  installed_at = final_installation$installed_at,
  verified_at = Sys.time(),
  status = "SUCCESS",
  stringsAsFactors = FALSE
)

write.csv(
  installation_summary,
  file.path(
    db_report_dir,
    "vocabulary_installation_summary.csv"
  ),
  row.names = FALSE
)

saveRDS(
  list(
    package_id = package_id,
    installation = installation_summary,
    counts = final_counts,
    versions = vocabulary_versions
  ),
  manifest
)


# ------------------------------------------------------------
# 17. Display final installation summary
# ------------------------------------------------------------

message("")
message("==============================================")
message("VOCABULARY INSTALLATION SUMMARY")
message("==============================================")

print(
  data.frame(
    table = names(final_counts),
    records = unname(final_counts)
  ),
  row.names = FALSE
)

message("")
message("Database: ", db_name)
message("Package ID: ", package_id)
message("Installation action: ", installation_action)
message("Installation policy: ", db_vocab_policy)

message(
  "Total vocabulary records: ",
  format(sum(final_counts), big.mark = ",")
)

message(
  "Total concepts: ",
  format(final_counts["concept"], big.mark = ",")
)

message("Reports directory: ", db_report_dir)

message("==============================================")
message("SUCCESS: OMOP vocabulary installation completed.")
message("Proceeding to mapped concept verification.")
message("==============================================")
message("")
