# KIU OMOP ETL — 10 observation
# Temporary variables are isolated from the shared ETL environment.

out[["observation"]] <- local({
  x <- src$observations
  n <- nrow(x)
  status <- x$source_code %in% c("KIU_OBS_HIV_STATUS","KIU_OBS_ALCOHOL_USE","KIU_OBS_SMOKING_STATUS")
  a <- data.frame(ref(x),observation_concept_id=map("Observations_usagi.csv",x$source_code),
  observation_date=date(x$observation_date),observation_type_concept_id=constant(32809L,
  n),value_as_string=ifelse(status,x$value,NA_character_),value_as_concept_id=map("Observation_values_usagi.csv",
  x$value_code,optional=TRUE),observation_source_value=x$observation,observation_source_concept_id=constant(0L,
  n),value_source_value=x$value)
  x <- redirected
  n <- nrow(x)
  b <- data.frame(ref(x),observation_concept_id=map("Conditions_symptoms_usagi.csv",
  x$source_code),observation_date=date(x$symptom_date),observation_type_concept_id=constant(32809L,
  n),value_as_string=rep(NA_character_,n),value_as_concept_id=rep(NA_integer_,
  n),observation_source_value=x$symptom,observation_source_concept_id=constant(0L,
  n),value_source_value=rep(NA_character_,n))
  y <- rbind(a,b)
  y$observation_id <- ids(y)
  result <- y
  result
})
