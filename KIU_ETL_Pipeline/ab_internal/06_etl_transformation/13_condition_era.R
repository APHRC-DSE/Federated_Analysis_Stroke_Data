# KIU OMOP ETL — 13 condition era
# Temporary variables are isolated from the shared ETL environment.

out[["condition_era"]] <- local({
  result <- era(out$condition_occurrence,"condition","condition_start_date",
  "condition_start_date","condition_occurrence_count")
  result
})
