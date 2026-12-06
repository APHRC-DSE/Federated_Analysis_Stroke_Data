# ============================================================
# KIU STROKE OMOP CDM ETL
# File: aa_config/helpers.R
# Purpose: Shared functions for ETL transformation and validation
# ============================================================


# 1. DATA IMPORT AND VALIDATION -------------------------------

# Read CSV files while preserving original source values
read <- function(path) {
  read.csv(
    path,
    colClasses = "character",
    na.strings = "",
    check.names = FALSE,
    fileEncoding = "UTF-8-BOM"
  )
}

# Stop the pipeline when a validation condition fails
fail <- function(ok, msg) {
  if (!isTRUE(ok)) stop(msg, call. = FALSE)
}


# 2. DATA TYPE CONVERSION -------------------------------------

# Convert source values to numeric and detect invalid values
num <- function(x) {
  y <- suppressWarnings(as.numeric(x))
  fail(!any(!is.na(x) & is.na(y)), "Invalid numeric value")
  y
}

# Convert source values to standard dates
date <- function(x) {
  y <- as.Date(x, format = "%Y-%m-%d")
  fail(!any(!is.na(x) & is.na(y)), "Invalid date")
  y
}


# 3. LOOKUPS AND CONCEPT MAPPING ------------------------------

# Retrieve matching values and detect missing or ambiguous keys
lookup <- function(x, keys, values, optional = FALSE) {
  fail(anyDuplicated(keys) == 0L, "Ambiguous lookup keys")
  
  i <- match(x, keys)
  
  fail(!any(is.na(i) & !is.na(x)), "Unrecognized lookup key")
  
  if (!optional) fail(!anyNA(i), "Missing lookup key")
  
  values[i]
}

# Retrieve approved concept IDs or other fields from Usagi mappings
map <- function(file, x, key = "sourceCode",
                field = "conceptId", optional = FALSE) {
  
  m <- maps[[file]]
  v <- m[[field]]
  
  if (field == "conceptId") v <- as.integer(v)
  
  pairs <- unique(data.frame(key = m[[key]], value = v))
  pairs <- pairs[pairs$key %in% x, , drop = FALSE]
  
  lookup(x, pairs$key, pairs$value, optional)
}

# Retrieve approved concepts from the constants lookup file
concept <- function(key) {
  v <- constants$concept_id[match(key, constants$key)]
  
  fail(length(v) == 1 && !is.na(v),
       paste("Missing approved constant", key))
  
  as.integer(v)
}


# 4. IDENTIFIER GENERATION AND LINKAGE ------------------------

# Generate sequential record identifiers
ids <- function(x) {
  seq_len(nrow(x))
}

# Retrieve the OMOP person ID for each source patient
pid <- function(x) {
  lookup(x, src$patients$patient_id, seq_len(nrow(src$patients)))
}

# Retrieve the OMOP visit ID for each source patient
vid <- function(x) {
  lookup(x, src$admissions$patient_id, seq_len(nrow(src$admissions)))
}

# Link clinical records to their corresponding person and visit
ref <- function(x) {
  data.frame(
    person_id = pid(x$patient_id),
    visit_occurrence_id = vid(x$patient_id)
  )
}


# 5. CONSTANT VALUE ASSIGNMENT -------------------------------

# Repeat a fixed value for the required number of records
constant <- function(k, n) {
  rep(k, n)
}