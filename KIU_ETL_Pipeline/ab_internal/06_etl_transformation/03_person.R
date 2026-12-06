# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 03: PERSON
# ============================================================
#
# Purpose:
# Transform patient demographic information into the
# standardized OMOP PERSON table.
#
# Source table:
#   patients.csv
#
# Source variables:
#   patient_id
#   sex
#   year_of_birth_est
#   district
#   country
#   health_facility
#
# Target table:
#   OMOP CDM PERSON
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   PERSON table, pages 4-5.
#
# Dependencies:
#   Transformation 01: LOCATION
#   Transformation 02: CARE_SITE
#
# Expected output:
#   One PERSON record per source patient.
#
# ============================================================


# ============================================================
# 1. TRANSFORMATION: SOURCE DATA TO OMOP PERSON
# ============================================================
#
# local() isolates temporary variables from the shared
# ETL environment, preventing accidental interference
# with other transformation scripts.

out[["person"]] <- local({
  
  
  # ----------------------------------------------------------
  # 1.1 Retrieve the patient source data
  # ----------------------------------------------------------
  #
  # The patients source table contains one record per
  # patient, including demographic and geographical
  # information.
  #
  # Each source record will produce one OMOP PERSON record.
  
  x <- src$patients
  
  
  # ----------------------------------------------------------
  # 1.2 Validate the healthcare facility
  # ----------------------------------------------------------
  #
  # The current KIU Stroke implementation represents
  # a single healthcare facility:
  #
  # Kampala International University Teaching Hospital.
  #
  # All patients must therefore have KIUTH recorded as
  # their healthcare facility.
  #
  # Stop the transformation if an unexpected facility
  # is encountered, rather than assigning an incorrect
  # care_site_id.
  
  fail(
    all(x$health_facility == "KIUTH"),
    "Unexpected facility"
  )
  
  
  # ----------------------------------------------------------
  # 1.3 Generate standardized patient identifiers
  # ----------------------------------------------------------
  #
  # Generate a sequential OMOP person_id for every
  # patient record.
  #
  # The original hospital patient identifier is not used
  # as the OMOP primary key.
  #
  # Instead, it is retained in person_source_value to
  # support traceability and subsequent patient lookups.
  
  person_ids <- ids(x)
  
  
  # ----------------------------------------------------------
  # 1.4 Standardize gender information
  # ----------------------------------------------------------
  #
  # Map the source sex variable to standard OMOP
  # Gender domain concepts.
  #
  # Mapping rules:
  #
  #   Female -> 8532
  #   Male   -> 8507
  #   Other, missing or unmatched -> 0
  #
  # Concept ID 0 indicates that no matching standard
  # concept has been assigned.
  #
  # The original source value is retained separately
  # in gender_source_value.
  
  gender_ids <- ifelse(
    x$sex %in% "Female",
    8532L,
    ifelse(
      x$sex %in% "Male",
      8507L,
      0L
    )
  )
  
  
  # ----------------------------------------------------------
  # 1.5 Retrieve the estimated year of birth
  # ----------------------------------------------------------
  #
  # The source dataset contains patient age rather than
  # a complete date of birth.
  #
  # During source data preparation, year_of_birth_est
  # was derived using:
  #
  #   Year of admission - Patient age
  #
  # At this stage, copy the previously estimated year
  # of birth and convert it to numeric format using
  # the existing num() helper function.
  #
  # Do not invent a month, day or complete birth date.
  #
  # The estimated year of birth should not be interpreted
  # as a verified year of birth.
  
  birth_years <- num(x$year_of_birth_est)
  
  
  # ----------------------------------------------------------
  # 1.6 Assign race and ethnicity concept identifiers
  # ----------------------------------------------------------
  #
  # Race and ethnicity are not collected in the
  # KIU Stroke source dataset.
  #
  # However, race_concept_id and ethnicity_concept_id
  # are required fields in the OMOP PERSON table.
  #
  # Assign concept ID 0 to indicate that no standard
  # concept is available.
  #
  # Do not infer race or ethnicity from country,
  # district, nationality or other patient information.
  
  race_id <- 0L
  
  ethnicity_id <- 0L
  
  
  # ----------------------------------------------------------
  # 1.7 Construct patient geographical lookup keys
  # ----------------------------------------------------------
  #
  # Combine each patient's district and country using
  # the location_key() function defined during the
  # LOCATION transformation.
  #
  # Example:
  #
  #   Bushenyi | Uganda
  #
  # Using the same key construction method ensures
  # consistency between PERSON and LOCATION.
  
  patient_location_keys <- location_key(
    x$district,
    x$country
  )
  
  
  # ----------------------------------------------------------
  # 1.8 Retrieve standardized location identifiers
  # ----------------------------------------------------------
  #
  # Match each patient's geographical lookup key against
  # the previously transformed LOCATION table.
  #
  # Retrieve the corresponding location_id.
  #
  # Multiple patients living in the same district and
  # country will reference the same LOCATION record.
  #
  # This establishes the foreign-key relationship
  # between PERSON and LOCATION.
  
  patient_location_ids <- lookup(
    patient_location_keys,
    out$location$location_source_value,
    out$location$location_id
  )
  
  
  # ----------------------------------------------------------
  # 1.9 Assign the healthcare facility identifier
  # ----------------------------------------------------------
  #
  # Transformation 02 created one CARE_SITE record
  # representing KIUTH, with care_site_id = 1.
  #
  # Since all patients have been validated as belonging
  # to KIUTH, assign the same care_site_id to every
  # PERSON record.
  #
  # This establishes the relationship between PERSON
  # and CARE_SITE.
  
  patient_care_site_id <- 1L
  
  
  # ----------------------------------------------------------
  # 1.10 Construct the standardized OMOP PERSON table
  # ----------------------------------------------------------
  #
  # Combine the transformed demographic variables,
  # standardized concepts, geographical identifiers
  # and healthcare facility identifiers.
  #
  # Optional fields unavailable in the source are
  # omitted and remain NULL when loaded into the
  # official OMOP database structure.
  
  result <- data.frame(
    
    # --------------------------------------------------------
    # PERSON_ID
    # --------------------------------------------------------
    # Unique OMOP patient identifier.
    #
    # Primary key of the PERSON table.
    
    person_id = person_ids,
    
    
    # --------------------------------------------------------
    # GENDER_CONCEPT_ID
    # --------------------------------------------------------
    # Standardized OMOP concept representing the
    # patient's recorded sex.
    
    gender_concept_id = gender_ids,
    
    
    # --------------------------------------------------------
    # YEAR_OF_BIRTH
    # --------------------------------------------------------
    # Estimated year of birth obtained from the
    # prepared source dataset.
    
    year_of_birth = birth_years,
    
    
    # --------------------------------------------------------
    # RACE_CONCEPT_ID
    # --------------------------------------------------------
    # Concept ID 0 because race is not collected.
    
    race_concept_id = race_id,
    
    
    # --------------------------------------------------------
    # ETHNICITY_CONCEPT_ID
    # --------------------------------------------------------
    # Concept ID 0 because ethnicity is not collected.
    
    ethnicity_concept_id = ethnicity_id,
    
    
    # --------------------------------------------------------
    # LOCATION_ID
    # --------------------------------------------------------
    # Foreign key referencing the patient's geographical
    # location in the LOCATION table.
    
    location_id = patient_location_ids,
    
    
    # --------------------------------------------------------
    # CARE_SITE_ID
    # --------------------------------------------------------
    # Foreign key referencing KIUTH in the CARE_SITE table.
    
    care_site_id = patient_care_site_id,
    
    
    # --------------------------------------------------------
    # PERSON_SOURCE_VALUE
    # --------------------------------------------------------
    # Preserve the original source patient identifier.
    #
    # This supports source-to-target traceability and
    # allows subsequent clinical records to be linked
    # to the correct OMOP person_id.
    
    person_source_value = x$patient_id,
    
    
    # --------------------------------------------------------
    # GENDER_SOURCE_VALUE
    # --------------------------------------------------------
    # Preserve the original recorded sex value before
    # standardization into an OMOP concept identifier.
    
    gender_source_value = x$sex
    
  )
  
  
  # ----------------------------------------------------------
  # 1.11 Return the transformed PERSON table
  # ----------------------------------------------------------
  #
  # The resulting data frame is assigned to:
  #
  #   out[["person"]]
  #
  # Subsequent clinical transformations use this table
  # to retrieve the standardized person_id associated
  # with each original source patient identifier.
  
  result
  
})