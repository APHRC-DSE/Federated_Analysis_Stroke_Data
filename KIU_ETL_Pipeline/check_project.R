# ============================================================
# KIU STROKE OMOP CDM ETL
# File: check_project.R
# Purpose: Validate R script syntax without executing the ETL
# ============================================================

# 1. Identify all pipeline R scripts
files <- c(
  list.files(
    "aa_config",
    pattern = "[.]R$",
    recursive = TRUE,
    full.names = TRUE
  ),
  list.files(
    "ab_internal",
    pattern = "[.]R$",
    recursive = TRUE,
    full.names = TRUE
  ),
  list.files(pattern = "^0[0-4]_.*[.]R$")
)

# 2. Check the syntax of each script
for (f in files) {
  parse(file = f)
  message("Parsed: ", f)
}

# 3. Report successful syntax validation
message("SUCCESS: All selected R files parsed successfully.")
message("Database connections and runtime logic have not been tested.")
