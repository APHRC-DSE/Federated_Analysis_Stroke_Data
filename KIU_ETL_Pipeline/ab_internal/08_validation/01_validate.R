# Validate exact table names, primary keys and patient/visit relationships.
local({
  keys <- c(location="location_id", care_site="care_site_id", person="person_id",
    visit_occurrence="visit_occurrence_id", observation_period="observation_period_id",
    condition_occurrence="condition_occurrence_id", drug_exposure="drug_exposure_id",
    procedure_occurrence="procedure_occurrence_id", measurement="measurement_id",
    observation="observation_id", death="person_id", drug_era="drug_era_id",
    condition_era="condition_era_id", dose_era="dose_era_id")
  fail(setequal(names(out), c(names(keys), "cdm_source")), "Missing or unexpected OMOP tables")
  visits <- out[["visit_occurrence"]]
  people <- out[["person"]]
  for (table_name in names(keys)) {
    data <- out[[table_name]]
    key <- keys[[table_name]]
    fail(is.data.frame(data) && key %in% names(data), paste("Missing primary key:", table_name, key))
    fail(!anyNA(data[[key]]) && !anyDuplicated(data[[key]]), paste("Invalid primary key:", table_name))
    if ("person_id" %in% names(data)) {
      fail(all(data$person_id %in% people$person_id), paste("Invalid person:", table_name))
    }
    if ("visit_occurrence_id" %in% names(data)) {
      index <- match(data$visit_occurrence_id, visits$visit_occurrence_id)
      fail(!anyNA(index), paste("Invalid visit:", table_name, "count", sum(is.na(index))))
      fail(all(data$person_id == visits$person_id[index]), paste("Visit/person mismatch:", table_name))
    }
    for (field in grep("(_start_date|_end_date|death_date|year_of_birth)$", names(data), value=TRUE)) {
      fail(!anyNA(data[[field]]), paste("Missing required:", table_name, field))
    }
    for (field in grep("_start_date$", names(data), value=TRUE)) {
      end_field <- sub("_start_date$", "_end_date", field)
      if (end_field %in% names(data)) fail(all(data[[end_field]] >= data[[field]]), paste("Reversed dates:", table_name))
    }
  }
  expected <- c(person=nrow(src$patients), visit_occurrence=nrow(src$admissions),
    observation_period=nrow(src$admissions), care_site=1L,
    condition_occurrence=nrow(src$conditions)+nrow(src$symptoms)-nrow(redirected),
    observation=nrow(src$observations)+nrow(redirected),
    measurement=nrow(src$vital_signs)+nrow(src$lab_results),
    drug_exposure=nrow(src$drugs), procedure_occurrence=nrow(src$procedures),
    death=sum(src$admissions$outcome_event=="Died"), dose_era=0L, cdm_source=1L)
  for (table_name in names(expected)) fail(nrow(out[[table_name]]) == expected[[table_name]], paste("Count mismatch:", table_name))
  fail(all(people$location_id %in% out$location$location_id), "Invalid person location")
  fail(all(people$care_site_id %in% out$care_site$care_site_id), "Invalid person care site")
  fail(all(visits$care_site_id %in% out$care_site$care_site_id), "Invalid visit care site")
  fail(all(out$care_site$location_id %in% out$location$location_id), "Invalid care site location")
})
message("SUCCESS: Structural validation and reconciliation passed.")
