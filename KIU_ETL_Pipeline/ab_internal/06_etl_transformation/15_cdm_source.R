# KIU OMOP ETL — 15 cdm source
# Temporary variables are isolated from the shared ETL environment.

out[["cdm_source"]] <- local({
  result <- data.frame(cdm_source_name="KIU Stroke",cdm_source_abbreviation="KIU",
  cdm_holder="KIUTH",source_description="Prepared stroke tables",source_release_date=as.Date("2026-11-08"),
  cdm_release_date=Sys.Date(),cdm_version="5.4",vocabulary_version="2026-08-29",
  cdm_version_concept_id=concept("CDM v5.4"))
  result
})
