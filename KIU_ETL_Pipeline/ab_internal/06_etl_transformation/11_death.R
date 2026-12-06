# KIU OMOP ETL — 11 death
# Temporary variables are isolated from the shared ETL environment.

out[["death"]] <- local({
  x <- src$admissions[src$admissions$outcome_event=="Died",]
  result <- data.frame(person_id=pid(x$patient_id),death_date=date(x$death_date),
  death_type_concept_id=constant(32809L,nrow(x)))
  result
})
