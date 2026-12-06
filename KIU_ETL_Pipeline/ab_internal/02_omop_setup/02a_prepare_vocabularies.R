
# ============================================================
# KIU OMOP CDM ETL PIPELINE
# 02a_prepare_vocabularies.R
#
# Purpose:
#   1. Preserve original Athena vocabulary files.
#   2. Prepare a private working copy.
#   3. Detect whether CPT4 processing is required.
#   4. Support Athena packages without CPT4.
#   5. Process CPT4 using an authorized UMLS API key.
#   6. Verify concept preservation and uniqueness.
#   7. Cache successfully prepared vocabulary packages.
# ============================================================


# ------------------------------------------------------------
# 1. Check dependencies
# ------------------------------------------------------------

db_assert(
  requireNamespace("data.table", quietly = TRUE),
  "Install data.table before preparing vocabularies."
)


# ------------------------------------------------------------
# 2. Identify original Athena vocabulary directory
# ------------------------------------------------------------

raw_dir <- normalizePath(
  db_vocab_dir,
  mustWork = TRUE
)

required_files <- paste0(
  toupper(db_vocab_tables),
  ".csv"
)

missing_files <- required_files[
  !file.exists(file.path(raw_dir, required_files))
]

db_assert(
  length(missing_files) == 0L,
  paste(
    "Missing required Athena CSV files:",
    paste(missing_files, collapse = ", ")
  )
)

message("Athena source directory: ", raw_dir)


# ------------------------------------------------------------
# 3. Generate source package fingerprint
# ------------------------------------------------------------

inputs <- list.files(
  raw_dir,
  full.names = TRUE
)

inputs <- inputs[
  !file.info(inputs)$isdir
]

inputs <- sort(inputs)

source_hash <- tools::md5sum(inputs)

db_assert(
  !anyNA(source_hash),
  "Unable to calculate Athena source file checksums."
)

package_id <- local({
  
  hash_file <- tempfile()
  
  on.exit(unlink(hash_file))
  
  writeLines(
    paste(
      basename(names(source_hash)),
      unname(source_hash)
    ),
    hash_file
  )
  
  unname(tools::md5sum(hash_file))
  
})

message("Athena package ID: ", package_id)


# ------------------------------------------------------------
# 4. Configure prepared vocabulary directory
# ------------------------------------------------------------

prepared_dir <- file.path(
  "ac_data",
  "vocabulary_prepared",
  package_id
)

dir.create(
  prepared_dir,
  recursive = TRUE,
  showWarnings = FALSE
)

prepared_dir <- normalizePath(
  prepared_dir,
  mustWork = TRUE
)

marker <- file.path(
  prepared_dir,
  "prepared.rds"
)

dir.create(
  db_report_dir,
  recursive = TRUE,
  showWarnings = FALSE
)


# ------------------------------------------------------------
# 5. Helper: inspect concept file
# ------------------------------------------------------------

concept_ids <- function(path) {
  
  db_assert(
    file.exists(path),
    paste("Concept file does not exist:", path)
  )
  
  x <- data.table::fread(
    path,
    sep = "\t",
    quote = "",
    select = c(
      "concept_id",
      "vocabulary_id"
    ),
    showProgress = FALSE
  )
  
  db_assert(
    !anyNA(x$concept_id),
    "Missing concept identifiers detected."
  )
  
  db_assert(
    !anyDuplicated(x$concept_id),
    "Duplicate concept identifiers detected."
  )
  
  list(
    cpt = sum(
      x$vocabulary_id == "CPT4",
      na.rm = TRUE
    ),
    ids = x$concept_id,
    total = nrow(x)
  )
}


# ------------------------------------------------------------
# 6. Helper: identify whether CPT4 is selected
# ------------------------------------------------------------

cpt4_selected <- function(directory) {
  
  vocabulary_file <- file.path(
    directory,
    "VOCABULARY.csv"
  )
  
  vocab <- data.table::fread(
    vocabulary_file,
    sep = "\t",
    quote = "",
    select = "vocabulary_id",
    showProgress = FALSE
  )
  
  # The presence of a CPT4 vocabulary record is not
  # sufficient by itself to establish selection.
  #
  # Detect CPT4 using the actual CPT4 input file.
  
  has_cpt_input <- file.exists(
    file.path(directory, "CONCEPT_CPT4.csv")
  )
  
  list(
    selected = has_cpt_input,
    registered = "CPT4" %in% vocab$vocabulary_id
  )
}


# ------------------------------------------------------------
# 7. Helper: retrieve prepared file checksums
# ------------------------------------------------------------

prepared_checksums <- function() {
  
  paths <- file.path(
    prepared_dir,
    required_files
  )
  
  db_assert(
    all(file.exists(paths)),
    "Prepared vocabulary files are incomplete."
  )
  
  hashes <- tools::md5sum(paths)
  
  db_assert(
    !anyNA(hashes),
    "Unable to calculate prepared file checksums."
  )
  
  setNames(
    unname(hashes),
    required_files
  )
}


# ------------------------------------------------------------
# 8. Validate existing prepared cache
# ------------------------------------------------------------

cache_valid <- FALSE

if (file.exists(marker)) {
  
  cached_metadata <- tryCatch(
    readRDS(marker),
    error = function(e) NULL
  )
  
  if (
    is.list(cached_metadata) &&
    identical(cached_metadata$version, 2L) &&
    identical(cached_metadata$package_id, package_id)
  ) {
    
    current_hashes <- tryCatch(
      prepared_checksums(),
      error = function(e) NULL
    )
    
    cache_valid <- (
      !is.null(current_hashes) &&
        identical(
          cached_metadata$checksums,
          current_hashes
        )
    )
  }
  
  if (cache_valid) {
    
    message(
      "SUCCESS: Verified prepared vocabulary cache found."
    )
    
  } else {
    
    message(
      "Prepared cache is outdated or invalid. ",
      "Rebuilding from original Athena files."
    )
    
    unlink(marker)
  }
}


# ------------------------------------------------------------
# 9. Prepare vocabulary files
# ------------------------------------------------------------

if (!cache_valid) {
  
  message("Preparing Athena vocabulary package...")
  
  # Remove stale files from previous failed preparation
  # attempts. The original Athena directory is untouched.
  
  stale_files <- list.files(
    prepared_dir,
    full.names = TRUE,
    all.files = TRUE,
    no.. = TRUE
  )
  
  if (length(stale_files) > 0L) {
    
    unlink(
      stale_files,
      recursive = TRUE,
      force = TRUE
    )
  }
  
  db_assert(
    all(
      file.copy(
        inputs,
        prepared_dir,
        overwrite = TRUE
      )
    ),
    "Unable to copy original Athena vocabulary files."
  )
  
  concept_path <- file.path(
    prepared_dir,
    "CONCEPT.csv"
  )
  
  before <- concept_ids(concept_path)
  
  cpt_info <- cpt4_selected(prepared_dir)
  
  cpt_status <- "not_selected"
  
  message("Original concepts: ", before$total)
  
  message("Existing CPT4 concepts: ", before$cpt)
  
  
  # ----------------------------------------------------------
  # 9A. CPT4 already present
  # ----------------------------------------------------------
  
  if (before$cpt > 0L) {
    
    cpt_status <- "already_present"
    
    message(
      "SUCCESS: CPT4 concepts already present. ",
      "Additional processing is not required."
    )
    
    
    # ----------------------------------------------------------
    # 9B. CPT4 not selected
    # ----------------------------------------------------------
    
  } else if (!cpt_info$selected) {
    
    cpt_status <- "not_selected"
    
    message(
      "CPT4 input file not detected."
    )
    
    message(
      "SUCCESS: CPT4 processing skipped."
    )
    
    message(
      "UMLS authentication is not required ",
      "for this vocabulary package."
    )
    
    
    # ----------------------------------------------------------
    # 9C. CPT4 selected but not processed
    # ----------------------------------------------------------
    
  } else {
    
    message(
      "CPT4 selected but concepts are not yet processed."
    )
    
    java_path <- Sys.which("java")
    
    db_assert(
      nzchar(java_path),
      "Java is required to process CPT4."
    )
    
    jar_path <- file.path(
      prepared_dir,
      "cpt4.jar"
    )
    
    db_assert(
      file.exists(jar_path),
      "Missing official Athena CPT4 Java utility."
    )
    
    db_assert(
      file.access(concept_path, mode = 2) == 0L,
      "CONCEPT.csv is not writable."
    )
    
    db_assert(
      file.access(prepared_dir, mode = 2) == 0L,
      "Prepared vocabulary directory is not writable."
    )
    
    
    # Retrieve authorized UMLS API key.
    # Never hardcode the key into this script.
    
    umls_api_key <- trimws(
      Sys.getenv(
        "UMLS_API_KEY",
        unset = ""
      )
    )
    
    if (
      !nzchar(umls_api_key) &&
      interactive() &&
      requireNamespace("rstudioapi", quietly = TRUE)
    ) {
      
      if (rstudioapi::isAvailable()) {
        
        umls_api_key <- rstudioapi::askForPassword(
          "Enter your authorized UMLS API key"
        )
        
        if (is.null(umls_api_key)) {
          umls_api_key <- ""
        }
      }
    }
    
    db_assert(
      nzchar(umls_api_key),
      paste(
        "CPT4 processing requires an authorized UMLS API key.",
        "Configure UMLS_API_KEY before execution.",
        "Alternatively, download an Athena package without",
        "CPT4 if your approved mappings do not require it."
      )
    )
    
    db_assert(
      !grepl(
        "^https?://",
        umls_api_key,
        ignore.case = TRUE
      ),
      "UMLS_API_KEY contains a URL instead of an API key."
    )
    
    
    # Execute the official CPT4 utility.
    #
    # Based on the supplied Athena launcher:
    # java -Dumls-apikey=%1 -jar cpt4.jar 5
    
    message(
      "Running authorized CPT4 processing..."
    )
    
    status <- local({
      
      old_dir <- getwd()
      
      on.exit(setwd(old_dir))
      
      setwd(prepared_dir)
      
      # Capture output in memory rather than writing
      # potentially sensitive authentication details
      # directly into persistent logs.
      
      result <- tryCatch(
        
        suppressWarnings(
          system2(
            command = java_path,
            args = c(
              shQuote(
                paste0(
                  "-Dumls-apikey=",
                  umls_api_key
                )
              ),
              "-jar",
              "cpt4.jar",
              "5"
            ),
            stdout = TRUE,
            stderr = TRUE,
            wait = TRUE,
            timeout = 3600
          )
        ),
        
        error = function(e) {
          structure(
            conditionMessage(e),
            status = 1L
          )
        }
      )
      
      exit_status <- attr(result, "status")
      
      if (is.null(exit_status)) {
        exit_status <- 0L
      }
      
      # Remove the API key before saving diagnostic output.
      
      safe_output <- gsub(
        umls_api_key,
        "[REDACTED]",
        as.character(result),
        fixed = TRUE
      )
      
      writeLines(
        safe_output,
        file.path(
          normalizePath(
            old_dir,
            mustWork = TRUE
          ),
          db_report_dir,
          "cpt_processing.log"
        )
      )
      
      as.integer(exit_status)
      
    })
    
    # Remove the temporary key variable.
    rm(umls_api_key)
    
    db_assert(
      identical(status, 0L),
      paste(
        "CPT4 processing failed.",
        "Exit status:", status,
        "Review cpt_processing.log and the official",
        "Athena utility logs."
      )
    )
    
    
    # Verify the utility actually added CPT4 concepts.
    
    after <- concept_ids(concept_path)
    
    missing_original <- sum(
      !before$ids %in% after$ids
    )
    
    db_assert(
      after$cpt > 0L,
      paste(
        "CPT4 utility completed but no CPT4 concepts",
        "were added to CONCEPT.csv.",
        "Check UMLS authorization, Java connectivity",
        "and official Athena utility logs."
      )
    )
    
    db_assert(
      missing_original == 0L,
      paste(
        "CPT4 processing removed",
        missing_original,
        "original concepts."
      )
    )
    
    cpt_status <- "processed"
    
    message(
      "SUCCESS: CPT4 concepts available: ",
      after$cpt
    )
  }
  
  
  # ----------------------------------------------------------
  # 10. Final concept validation
  # ----------------------------------------------------------
  
  final <- concept_ids(concept_path)
  
  missing_original <- sum(
    !before$ids %in% final$ids
  )
  
  db_assert(
    missing_original == 0L,
    "Original Athena concepts were lost during preparation."
  )
  
  if (cpt_info$selected) {
    
    db_assert(
      final$cpt > 0L,
      "CPT4 was selected but its concepts are absent."
    )
  }
  
  db_assert(
    all(
      file.exists(
        file.path(
          prepared_dir,
          required_files
        )
      )
    ),
    "Required prepared vocabulary files are missing."
  )
  
  
  # ----------------------------------------------------------
  # 11. Generate preparation audit report
  # ----------------------------------------------------------
  
  preparation_report <- data.frame(
    
    package_id = package_id,
    
    cpt4_input_detected = cpt_info$selected,
    
    cpt4_registered = cpt_info$registered,
    
    cpt4_status = cpt_status,
    
    original_concepts = before$total,
    
    prepared_concepts = final$total,
    
    original_cpt4_concepts = before$cpt,
    
    prepared_cpt4_concepts = final$cpt,
    
    missing_original_concepts = missing_original,
    
    prepared_at = format(
      Sys.time(),
      "%Y-%m-%d %H:%M:%S"
    ),
    
    stringsAsFactors = FALSE
  )
  
  write.csv(
    preparation_report,
    file.path(
      db_report_dir,
      "vocabulary_preparation_report.csv"
    ),
    row.names = FALSE
  )
  
  print(preparation_report)
  
  
  # ----------------------------------------------------------
  # 12. Save verified cache metadata
  # ----------------------------------------------------------
  
  saveRDS(
    list(
      version = 2L,
      package_id = package_id,
      checksums = prepared_checksums(),
      cpt4_status = cpt_status,
      prepared_at = Sys.time()
    ),
    marker
  )
  
  message(
    "SUCCESS: Athena vocabulary preparation completed."
  )
}


# ------------------------------------------------------------
# 13. Verify final prepared package
# ------------------------------------------------------------

metadata <- readRDS(marker)

db_assert(
  identical(
    metadata$checksums,
    prepared_checksums()
  ),
  paste(
    "Prepared vocabulary files have changed.",
    "Remove the affected prepared cache and retry."
  )
)

message("Prepared Athena package: ", package_id)

message("Prepared directory: ", prepared_dir)

message("CPT4 status: ", metadata$cpt4_status)

message(
  "SUCCESS: Vocabulary package ready for integrity validation."
)
