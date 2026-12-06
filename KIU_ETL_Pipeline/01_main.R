# Run from the project root: source("01_main.R")
source("aa_config/dependencies.R")
source("00_run_config.R")
source("aa_config/settings.R")
source("aa_config/helpers.R")
source("aa_config/eras.R")
source("ab_internal/05_data_preparation/01_import.R")
out <- list()
transformation_files <- c(
  "01_location.R",
  "02_care_site.R",
  "03_person.R",
  "04_visit_occurrence.R",
  "05_observation_period.R",
  "06_condition_occurrence.R",
  "07_drug_exposure.R",
  "08_procedure_occurrence.R",
  "09_measurement.R",
  "10_observation.R",
  "11_death.R",
  "12_drug_era.R",
  "13_condition_era.R",
  "14_dose_era.R",
  "15_cdm_source.R"
)
for (script_name in transformation_files) {
  table_name <- sub("^[0-9]+_", "", sub("[.]R$", "", script_name))
  message("Running: ", script_name)
  source(file.path("ab_internal/06_etl_transformation", script_name), local=FALSE)
  fail(is.data.frame(out[[table_name]]), paste("Missing output:", table_name))
  if (table_name == "visit_occurrence") {
    fail("visit_occurrence_id" %in% names(out[[table_name]]), "Missing visit ID column")
    fail(nrow(out[[table_name]]) == nrow(src$admissions), "Visit count mismatch")
  }
  if ("visit_occurrence" %in% names(out)) {
    fail("visit_occurrence_id" %in% names(out[["visit_occurrence"]]), paste("Visit IDs lost after", script_name))
  }
  message("Created ", table_name, ": ", nrow(out[[table_name]]), " rows")
}
source("ab_internal/08_validation/01_validate.R")
dir.create(output_dir, recursive=TRUE, showWarnings=FALSE)
for (table_name in names(out)) {
  write.csv(out[[table_name]], file.path(output_dir, paste0(table_name,".csv")), row.names=FALSE, na="")
}
etl_summary <- data.frame(table=names(out), records=vapply(out,nrow,integer(1)), row.names=NULL)
write.csv(etl_summary,file.path(output_dir,"etl_summary.csv"),row.names=FALSE)
print(etl_summary)
message("Transformation complete. Database loading not executed.")
