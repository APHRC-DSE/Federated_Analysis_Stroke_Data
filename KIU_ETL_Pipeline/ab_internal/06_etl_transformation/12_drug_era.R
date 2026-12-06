# KIU OMOP ETL — 12 drug era
# Temporary variables are isolated from the shared ETL environment.

out[["drug_era"]] <- local({
  result <- era(out$drug_exposure,"drug","drug_exposure_start_date","drug_exposure_end_date",
  "drug_exposure_count",TRUE)
  result
})
