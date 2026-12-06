# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 02: CARE_SITE
# ============================================================
#
# Purpose:
# Create a standardized record representing the healthcare
# facility where the patients received clinical care.
#
# Source table:
#   patients.csv
#
# Source variable:
#   health_facility
#
# Target table:
#   OMOP CDM CARE_SITE
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   CARE_SITE table, page 25.
#
# Dependencies:
#   LOCATION must be created before CARE_SITE.
#
# Downstream tables:
#   PERSON
#   VISIT_OCCURRENCE
#
# Expected output:
#   One CARE_SITE record representing KIUTH.
#
# ============================================================


# ============================================================
# 1. TRANSFORMATION: SOURCE DATA TO OMOP CARE_SITE
# ============================================================
#
# local() isolates temporary variables from the shared
# ETL environment, preventing accidental overwriting of
# variables used by other transformation scripts.

out[["care_site"]] <- local({
  
  
  # ----------------------------------------------------------
  # 1.1 Identify the healthcare facility
  # ----------------------------------------------------------
  #
  # All patients in the KIU Stroke dataset were recruited
  # from Kampala International University Teaching Hospital.
  #
  # Therefore, a single CARE_SITE record is sufficient.
  #
  # The facility identifier is assigned as a constant because
  # this dataset represents a single healthcare facility.
  
  facility_id <- 1L
  
  facility_name <-
    "Kampala International University Teaching Hospital (KIUTH)"
  
  facility_source_value <- "KIUTH"
  
  
  # ----------------------------------------------------------
  # 1.2 Assign the place-of-service concept
  # ----------------------------------------------------------
  #
  # OMOP uses standardized concept identifiers to describe
  # the type of healthcare setting where care is provided.
  #
  # Current implementation:
  #   Concept ID: 38004515
  #   Concept name: Hospital
  #   Vocabulary: Medicare Specialty
  #   Domain: Visit
  #
  # This concept replaced the original mapping document's
  # concept ID 8717 because the original concept was absent
  # from the installed Athena vocabulary.
  #
  # The current concept is retained to preserve the working
  # pipeline. Its semantic suitability should be confirmed
  # by the clinical and vocabulary experts.
  
  facility_service_concept_id <- 38004515L
  
  
  # ----------------------------------------------------------
  # 1.3 Identify the geographical location of the facility
  # ----------------------------------------------------------
  #
  # KIUTH is located in Bushenyi, Uganda.
  #
  # The LOCATION transformation has already created a
  # standardized record for this geographical location.
  #
  # Construct the same geographical key used in LOCATION.
  
  facility_location_key <- location_key(
    "Bushenyi",
    "Uganda"
  )
  
  
  # ----------------------------------------------------------
  # 1.4 Retrieve the corresponding LOCATION_ID
  # ----------------------------------------------------------
  #
  # Search the previously transformed LOCATION table
  # using the geographical key.
  #
  # Retrieve the corresponding location_id rather than
  # assigning an arbitrary or hard-coded location identifier.
  #
  # This establishes the relationship between CARE_SITE
  # and LOCATION.
  
  facility_location_id <- lookup(
    facility_location_key,
    out$location$location_source_value,
    out$location$location_id
  )
  
  
  # ----------------------------------------------------------
  # 1.5 Construct the OMOP CARE_SITE table
  # ----------------------------------------------------------
  #
  # Apply the source-to-target transformation rules.
  #
  # Optional fields unavailable in the source are omitted
  # and remain NULL when loaded into PostgreSQL.
  
  result <- data.frame(
    
    # --------------------------------------------------------
    # CARE_SITE_ID
    # --------------------------------------------------------
    # Assign a unique identifier to KIUTH.
    #
    # The identifier is fixed at 1 because there is only
    # one healthcare facility in this implementation.
    #
    # This becomes the primary key of CARE_SITE.
    
    care_site_id = facility_id,
    
    
    # --------------------------------------------------------
    # CARE_SITE_NAME
    # --------------------------------------------------------
    # Store the full descriptive name of the healthcare
    # facility represented by this record.
    
    care_site_name = facility_name,
    
    
    # --------------------------------------------------------
    # PLACE_OF_SERVICE_CONCEPT_ID
    # --------------------------------------------------------
    # Assign the current standardized concept identifier
    # representing the healthcare service setting.
    
    place_of_service_concept_id =
      facility_service_concept_id,
    
    
    # --------------------------------------------------------
    # LOCATION_ID
    # --------------------------------------------------------
    # Reference the geographical location of KIUTH.
    #
    # This is a foreign key linking CARE_SITE to LOCATION.
    
    location_id = facility_location_id,
    
    
    # --------------------------------------------------------
    # CARE_SITE_SOURCE_VALUE
    # --------------------------------------------------------
    # Preserve the healthcare facility abbreviation used
    # in the original source dataset.
    #
    # This supports traceability between the standardized
    # OMOP record and the original source information.
    
    care_site_source_value = facility_source_value
    
  )
  
  
  # ----------------------------------------------------------
  # 1.6 Return the transformed CARE_SITE table
  # ----------------------------------------------------------
  #
  # The resulting data frame is assigned to:
  #
  #   out[["care_site"]]
  #
  # It is subsequently used by the PERSON and
  # VISIT_OCCURRENCE transformations.
  
  result
  
})