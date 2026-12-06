# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 04: VISIT_OCCURRENCE
# ============================================================
#
# Purpose:
# Transform hospital admission records into standardized
# OMOP clinical encounter records.
#
# Source table:
#   admissions.csv
#
# Source variables:
#   patient_id
#   admission_date
#   visit_end_date
#   transfer_from_another_facility
#   outcome_event
#
# Target table:
#   OMOP CDM VISIT_OCCURRENCE
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   VISIT_OCCURRENCE table, pages 6-8.
#
# Dependencies:
#   Transformation 02: CARE_SITE
#   Transformation 03: PERSON
#
# Expected output:
#   One VISIT_OCCURRENCE record per source admission.
#
# ============================================================


# ============================================================
# 1. TRANSFORMATION: SOURCE DATA TO OMOP VISIT_OCCURRENCE
# ============================================================
#
# local() isolates temporary variables from the shared
# ETL environment, preventing accidental interference
# with other transformation scripts.

out[["visit_occurrence"]] <- local({
  
  
  # ----------------------------------------------------------
  # 1.1 Retrieve the source admission records
  # ----------------------------------------------------------
  #
  # The admissions source table contains information about
  # hospital admission dates, visit end dates, transfers
  # from other facilities and patient outcomes.
  #
  # Each source admission produces one OMOP visit record.
  
  x <- src$admissions
  
  n <- nrow(x)
  
  
  # ----------------------------------------------------------
  # 1.2 Validate the recorded clinical outcomes
  # ----------------------------------------------------------
  #
  # The mapping document defines three possible outcomes:
  #
  #   Improved : Patient's clinical condition improved.
  #   Died     : Patient died.
  #   LTFU     : Patient was lost to follow-up.
  #
  # Stop the transformation if an unexpected or missing
  # outcome is encountered.
  #
  # This prevents undocumented outcome categories from
  # being processed without review.
  
  fail(
    all(x$outcome_event %in% c("Improved", "Died", "LTFU")),
    "Unexpected outcome"
  )
  
  
  # ----------------------------------------------------------
  # 1.3 Generate standardized visit identifiers
  # ----------------------------------------------------------
  #
  # Generate a sequential visit_occurrence_id for every
  # admission record.
  #
  # This identifier becomes the primary key of the
  # VISIT_OCCURRENCE table.
  #
  # Subsequent clinical transformations use this identifier
  # to associate clinical events with the relevant visit.
  
  visit_ids <- ids(x)
  
  
  # ----------------------------------------------------------
  # 1.4 Retrieve standardized patient identifiers
  # ----------------------------------------------------------
  #
  # The PERSON transformation has already assigned a
  # standardized person_id to every patient.
  #
  # Use the existing pid() helper function to translate
  # the original source patient_id into its corresponding
  # OMOP person_id.
  #
  # Do not generate new patient identifiers here.
  #
  # This establishes the foreign-key relationship between
  # VISIT_OCCURRENCE and PERSON.
  
  patient_ids <- pid(x$patient_id)
  
  
  # ----------------------------------------------------------
  # 1.5 Assign the standardized visit concept
  # ----------------------------------------------------------
  #
  # All admission records in the current KIU Stroke
  # implementation represent inpatient hospital visits.
  #
  # OMOP standard concept:
  #
  #   Concept ID: 9201
  #   Concept name: Inpatient Visit
  #   Domain: Visit
  #
  # Assign this concept to every admission record.
  
  visit_concept_ids <- rep(9201L, n)
  
  
  # ----------------------------------------------------------
  # 1.6 Transform the visit start date
  # ----------------------------------------------------------
  #
  # Map the source admission_date directly to the
  # OMOP visit_start_date field.
  #
  # Use the existing date() helper function to convert
  # the source values into R Date format.
  #
  # The visit starts on the recorded hospital admission date.
  
  visit_start_dates <- date(x$admission_date)
  
  
  # ----------------------------------------------------------
  # 1.7 Transform the visit end date
  # ----------------------------------------------------------
  #
  # Map the prepared source visit_end_date directly to
  # the OMOP visit_end_date field.
  #
  # According to the source preparation and mapping rules,
  # the visit end date represents:
  #
  #   Improved : Recorded discharge/outcome date.
  #   Died     : Recorded death/outcome date.
  #   LTFU     : Recorded date of last contact.
  #
  # The visit end date has already been determined during
  # source data preparation.
  #
  # Therefore, do not recalculate it in this transformation.
  #
  # For LTFU patients, last contact is a project-specific
  # proxy for the visit end, not necessarily the actual
  # date of hospital discharge.
  
  visit_end_dates <- date(x$visit_end_date)
  
  
  # ----------------------------------------------------------
  # 1.8 Assign the visit type concept
  # ----------------------------------------------------------
  #
  # The visit type concept describes the provenance of
  # the visit information rather than the clinical setting.
  #
  # The KIU Stroke admission information was abstracted
  # from patient records into a case report form.
  #
  # OMOP concept:
  #
  #   Concept ID: 32809
  #   Concept name: Case Report Form
  #
  # Assign this type concept to every visit record.
  
  visit_type_ids <- rep(32809L, n)
  
  
  # ----------------------------------------------------------
  # 1.9 Assign the healthcare facility identifier
  # ----------------------------------------------------------
  #
  # The CARE_SITE transformation created one record
  # representing KIUTH with care_site_id = 1.
  #
  # All admission records belong to this healthcare
  # facility under the current single-site mapping design.
  #
  # Assign care_site_id = 1 to every visit.
  
  visit_care_site_ids <- rep(1L, n)
  
  
  # ----------------------------------------------------------
  # 1.10 Standardize the admission origin concept
  # ----------------------------------------------------------
  #
  # The source records whether a patient was transferred
  # from another healthcare facility.
  #
  # However, the specific referring facility and its
  # type of healthcare setting are not documented.
  #
  # Therefore, assign concept ID 0 to indicate that no
  # specific standardized admission origin is available.
  #
  # Do not infer the type of referring facility.
  
  admitted_from_ids <- rep(0L, n)
  
  
  # ----------------------------------------------------------
  # 1.11 Preserve admission origin source information
  # ----------------------------------------------------------
  #
  # Apply the following transformation rules:
  #
  #   Yes -> "Transferred from another facility"
  #   No  -> NA
  #
  # Missing transfer values also remain NA.
  # Other non-Yes values are treated as NA by the
  # existing transformation logic.
  #
  # This preserves evidence of a transfer without
  # inventing information about the referring facility.
  
  admitted_from_values <- ifelse(
    x$transfer_from_another_facility == "Yes",
    "Transferred from another facility",
    NA_character_
  )
  
  
  # ----------------------------------------------------------
  # 1.12 Standardize the discharge destination concept
  # ----------------------------------------------------------
  #
  # The source records the clinical outcome of the patient,
  # but does not explicitly record the discharge destination.
  #
  # Original mapping document:
  #
  #   Improved -> 8536 (Home)
  #   Died     -> 0
  #   LTFU     -> 0
  #
  # Revised implementation:
  #
  #   Improved -> 0
  #   Died     -> 0
  #   LTFU     -> 0
  #
  # Concept 8536 was not present in the installed vocabulary.
  #
  # More importantly, clinical improvement does not
  # necessarily mean that the patient was discharged home.
  #
  # Therefore, retain concept ID 0 for all visits rather
  # than assigning an unsupported discharge destination.
  #
  # This revised mapping decision requires expert approval.
  
  discharged_to_ids <- rep(0L, n)
  
  
  # ----------------------------------------------------------
  # 1.13 Preserve the original clinical outcome
  # ----------------------------------------------------------
  #
  # Retain the original outcome_event value for traceability:
  #
  #   Improved
  #   Died
  #   LTFU
  #
  # This follows the existing mapping document and the
  # working implementation.
  #
  # IMPORTANT:
  # discharged_to_source_value is intended to describe
  # the original discharge destination.
  #
  # Our source variable describes clinical outcome rather
  # than destination. Its use in this field therefore
  # requires semantic review by the clinical experts.
  #
  # Retain the existing behaviour until an alternative
  # representation has been agreed upon.
  
  discharged_to_values <- x$outcome_event
  
  
  # ----------------------------------------------------------
  # 1.14 Construct the OMOP VISIT_OCCURRENCE table
  # ----------------------------------------------------------
  #
  # Combine the generated identifiers, standardized concepts,
  # transformed dates and retained source values.
  #
  # Optional fields unavailable in the source are omitted.
  # These remain NULL when loaded into the official OMOP
  # database structure.
  
  result <- data.frame(
    
    # Primary key: unique identifier for each admission.
    visit_occurrence_id = visit_ids,
    
    # Foreign key: reference to the PERSON table.
    person_id = patient_ids,
    
    # Standard concept representing an inpatient visit.
    visit_concept_id = visit_concept_ids,
    
    # Date on which the hospital admission started.
    visit_start_date = visit_start_dates,
    
    # Prepared date on which the visit ended.
    visit_end_date = visit_end_dates,
    
    # Concept representing the provenance of visit data.
    visit_type_concept_id = visit_type_ids,
    
    # Foreign key: reference to the CARE_SITE table.
    care_site_id = visit_care_site_ids,
    
    # Standardized admission origin: unknown.
    admitted_from_concept_id = admitted_from_ids,
    
    # Source-derived description of facility transfer.
    admitted_from_source_value = admitted_from_values,
    
    # Standardized discharge destination: unknown.
    discharged_to_concept_id = discharged_to_ids,
    
    # Original clinical outcome retained for traceability.
    discharged_to_source_value = discharged_to_values
    
  )
  
  
  # ==========================================================
  # 2. TRANSFORMATION VALIDATION
  # ==========================================================
  
  
  # ----------------------------------------------------------
  # 2.1 Validate source-to-target record reconciliation
  # ----------------------------------------------------------
  #
  # Every source admission must produce exactly one
  # VISIT_OCCURRENCE record.
  #
  # No source admission should be silently dropped
  # or duplicated during transformation.
  
  fail(
    nrow(result) == n,
    "Visit occurrence record count mismatch"
  )
  
  
  # ----------------------------------------------------------
  # 2.2 Validate unique visit identifiers
  # ----------------------------------------------------------
  #
  # visit_occurrence_id is the primary key of the
  # VISIT_OCCURRENCE table.
  #
  # Duplicate identifiers would violate the relational
  # structure of the OMOP database.
  
  fail(
    !anyDuplicated(result$visit_occurrence_id),
    "Duplicate visit occurrence identifiers"
  )
  
  
  # ----------------------------------------------------------
  # 2.3 Report transformation status
  # ----------------------------------------------------------
  #
  # Display the number of transformed visit records
  # and confirm that the existing validation checks
  # have passed.
  
  message(
    "Visit occurrence records: ",
    nrow(result)
  )
  
  message(
    "SUCCESS: Visit occurrence transformation completed."
  )
  
  
  # ----------------------------------------------------------
  # 3. RETURN THE TRANSFORMED TABLE
  # ----------------------------------------------------------
  #
  # Assign the resulting data frame to:
  #
  #   out[["visit_occurrence"]]
  #
  # Subsequent clinical transformations reference this
  # table to associate clinical events with visits.
  
  result
  
})