
# ============================================================
# 01_configure.R
# Configure OMOP data quality assessment
# ============================================================

# 1. Required packages
quality_packages <- c(
  "rJava",
  "DatabaseConnector",
  "Achilles",
  "DataQualityDashboard"
)

missing_quality <- quality_packages[
  !vapply(
    quality_packages,
    requireNamespace,
    logical(1),
    quietly = TRUE
  )
]

if (length(missing_quality)) {
  install.packages(
    missing_quality,
    repos = "https://cloud.r-project.org"
  )
}

stopifnot(
  all(vapply(
    quality_packages,
    requireNamespace,
    logical(1),
    quietly = TRUE
  ))
)

# 2. Java compatibility
rJava::.jinit()

java_version <- rJava::.jcall(
  "java/lang/System",
  "S",
  "getProperty",
  "java.version"
)

java_major <- as.integer(
  sub("\\..*$", "", java_version)
)

message("Java version: ", java_version)

db_assert(
  !is.na(java_major) && java_major >= 17L,
  "Java 17 or later is required by this pipeline."
)

# 3. Define database schemas
quality_cdm_schema <- "cdm"
quality_vocab_schema <- "cdm"
quality_results_schema <- "results"
quality_cohort_schema <- "cdm"

# 4. Quality output directory
quality_dir <- "ac_data/reports/data_quality"

dir.create(
  quality_dir,
  recursive = TRUE,
  showWarnings = FALSE
)

# 5. Configure JDBC driver
jdbc_dir <- Sys.getenv(
  "DATABASECONNECTOR_JAR_FOLDER",
  "ac_data/jdbc"
)

dir.create(
  jdbc_dir,
  recursive = TRUE,
  showWarnings = FALSE
)

if (!length(list.files(
  jdbc_dir,
  pattern = "postgresql.*[.]jar$"
))) {
  DatabaseConnector::downloadJdbcDrivers(
    dbms = "postgresql",
    pathToDriver = jdbc_dir
  )
}

# 6. Configure database connection
quality_connection <-
  DatabaseConnector::createConnectionDetails(
    dbms = "postgresql",
    server = paste0(db_host, "/", db_name),
    port = db_port,
    user = db_user,
    password = kiu_password,
    pathToDriver = jdbc_dir
  )

# 7. Verify that clinical data exists
db_assert(
  db_count("person") > 0,
  "Load CDM first."
)

# 8. Verify required schemas
required_schemas <- unique(c(
  quality_cdm_schema,
  quality_vocab_schema,
  quality_results_schema,
  quality_cohort_schema
))

available_schemas <- DBI::dbGetQuery(
  kiu_con,
  "SELECT schema_name
   FROM information_schema.schemata"
)$schema_name

db_assert(
  all(required_schemas %in% available_schemas),
  "One or more required database schemas are missing."
)

# 9. Verify cohort tables
cohort_tables <- DBI::dbGetQuery(
  kiu_con,
  "SELECT table_name
   FROM information_schema.tables
   WHERE table_schema = $1
   AND table_name IN ('cohort', 'cohort_definition')",
  params = list(quality_cohort_schema)
)$table_name

db_assert(
  all(c("cohort", "cohort_definition") %in% cohort_tables),
  "Required cohort tables are missing."
)

# 10. Configuration summary
message("----------------------------------------")
message("DATA QUALITY CONFIGURATION")
message("----------------------------------------")
message("Database: ", db_name)
message("Java version: ", java_version)
message("CDM schema: ", quality_cdm_schema)
message("Vocabulary schema: ", quality_vocab_schema)
message("Results schema: ", quality_results_schema)
message("Cohort schema: ", quality_cohort_schema)
message("Reports directory: ", quality_dir)
message("----------------------------------------")
message("SUCCESS: Data quality configuration completed.")
