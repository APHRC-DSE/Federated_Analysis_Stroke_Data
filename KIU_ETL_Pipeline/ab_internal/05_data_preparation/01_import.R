# Import the nine source tables and ten approved mapping files.
source_names <- c("patients", "admissions", "conditions", "symptoms",
                  "observations", "vital_signs", "lab_results", "drugs", "procedures")
src <- setNames(lapply(source_names, function(table_name) {
  filename <- paste0(table_name, ".csv")
  data <- read(file.path(source_dir, filename))
  template <- read(file.path("ac_data/templates", filename))
  fail(identical(names(data), names(template)), paste("Schema mismatch:", filename))
  fail(!anyNA(data$patient_id) && all(nzchar(trimws(data$patient_id))),
       paste("Missing patient ID:", filename))
  data
}), source_names)
for (table_name in c("patients", "admissions")) {
  data <- src[[table_name]]
  fail(!anyDuplicated(data$patient_id), paste("Duplicate patient ID:", table_name))
  src[[table_name]] <- data[order(data$patient_id), , drop = FALSE]
}
fail(setequal(src$patients$patient_id, src$admissions$patient_id), "Patient/admission mismatch")
for (table_name in source_names) {
  fail(all(src[[table_name]]$patient_id %in% src$patients$patient_id),
       paste("Orphan patient:", table_name))
}
mapping_counts <- c("Conditions_symptoms_usagi.csv"=24L, "Observations_usagi.csv"=8L,
  "Observation_values_usagi.csv"=9L, "Vitals_usagi.csv"=7L, "Vital_units_usagi.csv"=5L,
  "Procedures_usagi.csv"=3L, "Lab_Test.csv"=101L, "lab_values.csv"=73L,
  "Lab_units.csv"=23L, "Drugs_usagi_final_2026-11-25.csv"=122L)
 maps <- setNames(lapply(names(mapping_counts), function(filename) {
  data <- read(file.path("ac_data/mappings", filename))
  fail(nrow(data) == mapping_counts[[filename]], paste("Mapping count:", filename))
  fail(all(data$mappingStatus == "APPROVED") && !anyNA(data$sourceCode) &&
       !anyDuplicated(data$sourceCode), paste("Mapping approval/key:", filename))
  data
}), names(mapping_counts))
constants <- read("ac_data/mappings/constants.csv")
units <- read("ac_data/mappings/lab_test_unit_lookup.csv")
if (mode == "development") {
  units <- read("ac_data/mappings/development_lab_units.csv")
  constants$concept_id[is.na(constants$concept_id)] <- "0"
} else {
  fail(!anyNA(constants$concept_id), "Production constants unresolved")
  fail(nrow(units) > 0L, "Production laboratory unit lookup is empty")
}
if (mode == "development") {
  bad <- which(src$patients$district == "Democratic Republic of the Congo" & src$patients$country == "Uganda")
  if(length(bad)) {
    dir.create("ac_data/reports/source_value_corrections",recursive=TRUE,showWarnings=FALSE)
    write.csv(src$patients[bad,c("patient_id","district","country")],"ac_data/reports/source_value_corrections/synthetic_location_original.csv",row.names=FALSE)
    src$patients$district[bad] <- NA_character_
    src$patients$country[bad] <- "Democratic Republic of the Congo"
    if(!"Democratic Republic of the Congo" %in% constants$key) constants <- rbind(constants,data.frame(key="Democratic Republic of the Congo",concept_id="0"))
  }
}
message("Imported nine source tables and 375 mappings.")
