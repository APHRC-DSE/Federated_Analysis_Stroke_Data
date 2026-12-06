# KIU OMOP ETL — 14 dose era
# Temporary variables are isolated from the shared ETL environment.

out[["dose_era"]] <- local({
  result <- data.frame(dose_era_id=integer(),person_id=integer(),drug_concept_id=integer(),
  unit_concept_id=integer(),dose_value=numeric(),dose_era_start_date=as.Date(character()),
  dose_era_end_date=as.Date(character()))
  result
})
