# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 05: OBSERVATION_PERIOD
# ============================================================
#
# Purpose:
# Define the period during which each patient's clinical
# information is expected to be captured in the database.
#
# Source table:
#   admissions.csv
#
# Source variables:
#   patient_id
#   admission_date
#   visit_end_date
#   outcome_date
#
# Target table:
#   OMOP CDM OBSERVATION_PERIOD
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   OBSERVATION_PERIOD table, pages 5-6.
#
# Dependencies:
#   Transformation 03: PERSON
#
# Expected output:
#   One observation period per patient under the current
#   single-admission study design.
#
# ============================================================


# ============================================================
# 1. TRANSFORMATION: SOURCE DATA TO OMOP OBSERVATION_PERIOD
# ============================================================
#
# local() isolates temporary variables from the shared
# ETL environment, preventing accidental interference
# with other transformation scripts.

out[["observation_period"]] <- local({
  
  
  # ----------------------------------------------------------
  # 1.1 Retrieve the source admission records
  # ----------------------------------------------------------
  #
  # The admissions source table contains the dates required
  # to determine the beginning and end of each patient's
  # observation period.
  #
  # Under the current KIU Stroke study design, each patient
  # has one admission record.
  
  x <- src$admissions
  
  
  # ----------------------------------------------------------
  # 1.2 Generate observation period identifiers
  # ----------------------------------------------------------
  #
  # Generate a sequential identifier for each observation
  # period using the existing ids() helper function.
  #
  # observation_period_id becomes the primary key of the
  # OBSERVATION_PERIOD table.
  
  observation_period_ids <- ids(x)
  
  
  # ----------------------------------------------------------
  # 1.3 Retrieve standardized patient identifiers
  # ----------------------------------------------------------
  #
  # The PERSON transformation has already assigned a
  # standardized person_id to every patient.
  #
  # Use the existing pid() helper function to retrieve
  # the corresponding person_id for each source patient_id.
  #
  # This establishes the foreign-key relationship between
  # OBSERVATION_PERIOD and PERSON.
  
  patient_ids <- pid(x$patient_id)
  
  
  # ----------------------------------------------------------
  # 1.4 Determine the observation period start date
  # ----------------------------------------------------------
  #
  # According to the approved mapping design, observation
  # begins on the date of hospital admission.
  #
  # Convert admission_date into R Date format using the
  # existing date() helper function.
  #
  # Historical clinical events occurring before admission
  # do not automatically extend the observation period.
  
  observation_start_dates <- date(x$admission_date)
  
  
  # ----------------------------------------------------------
  # 1.5 Prepare candidate observation period end dates
  # ----------------------------------------------------------
  #
  # Two source dates are considered when determining
  # the end of the observation period:
  #
  #   visit_end_date:
  #     Prepared end date of the hospital encounter.
  #
  #   outcome_date:
  #     Recorded discharge, death or last contact date.
  #
  # Convert both source variables into Date format before
  # comparing them.
  
  visit_end_dates <- date(x$visit_end_date)
  
  outcome_dates <- date(x$outcome_date)
  
  
  # ----------------------------------------------------------
  # 1.6 Select the latest available end date
  # ----------------------------------------------------------
  #
  # The mapping document defines the observation period
  # end date as the later of:
  #
  #   visit_end_date
  #   outcome_date
  #
  # pmax() calculates the parallel maximum, comparing
  # the two dates separately for each patient.
  #
  # Unlike max(), which returns one overall maximum,
  # pmax() returns one maximum value per patient.
  #
  # na.rm = TRUE allows an available date to be selected
  # when the other candidate date is missing.
  #
  # If both candidate dates are missing, the result is NA
  # before applying the fallback rule in the next step.
  
  end <- pmax(
    visit_end_dates,
    outcome_dates,
    na.rm = TRUE
  )
  
  
  # ----------------------------------------------------------
  # 1.7 Apply the missing-outcome-date fallback rule
  # ----------------------------------------------------------
  #
  # The mapping document specifies that if outcome_date
  # is missing, the observation period must end on the
  # admission date.
  #
  # Identify records with a missing source outcome_date.
  #
  # IMPORTANT:
  # This rule overrides the result of pmax(), even when
  # visit_end_date is available.
  #
  # Consequently, patients with missing outcome dates
  # receive an observation period that starts and ends
  # on their admission date.
  #
  # This preserves the existing project-specific rule
  # without introducing unsupported follow-up dates.
  
  missing_outcome <- is.na(x$outcome_date)
  
  end[missing_outcome] <-
    observation_start_dates[missing_outcome]
  
  
  # ----------------------------------------------------------
  # 1.8 Assign the observation period type concept
  # ----------------------------------------------------------
  #
  # The period_type_concept_id describes the provenance
  # of the observation period information.
  #
  # The KIU Stroke data were abstracted from patient
  # records into a case report form.
  #
  # OMOP concept:
  #
  #   Concept ID: 32809
  #   Concept name: Case Report Form
  #
  # Assign this concept to all observation periods.
  
  observation_period_type_id <- 32809L
  
  
  # ----------------------------------------------------------
  # 1.9 Construct the OMOP OBSERVATION_PERIOD table
  # ----------------------------------------------------------
  #
  # Combine the generated identifiers, patient references,
  # derived observation dates and provenance concept.
  #
  # All five fields are required fields in the OMOP
  # OBSERVATION_PERIOD table.
  
  result <- data.frame(
    
    # --------------------------------------------------------
    # OBSERVATION_PERIOD_ID
    # --------------------------------------------------------
    # Unique identifier for each observation period.
    #
    # Primary key of the OBSERVATION_PERIOD table.
    
    observation_period_id = observation_period_ids,
    
    
    # --------------------------------------------------------
    # PERSON_ID
    # --------------------------------------------------------
    # Foreign key referencing the standardized patient
    # identifier in the PERSON table.
    
    person_id = patient_ids,
    
    
    # --------------------------------------------------------
    # OBSERVATION_PERIOD_START_DATE
    # --------------------------------------------------------
    # Date from which the patient is considered observable
    # under the KIU Stroke study design.
    
    observation_period_start_date = observation_start_dates,
    
    
    # --------------------------------------------------------
    # OBSERVATION_PERIOD_END_DATE
    # --------------------------------------------------------
    # Latest of the visit end date and outcome date,
    # subject to the missing-outcome-date fallback rule.
    
    observation_period_end_date = end,
    
    
    # --------------------------------------------------------
    # PERIOD_TYPE_CONCEPT_ID
    # --------------------------------------------------------
    # Standardized concept describing the provenance
    # of the observation period information.
    
    period_type_concept_id = observation_period_type_id
    
  )
  
  
  # ----------------------------------------------------------
  # 1.10 Return the transformed OBSERVATION_PERIOD table
  # ----------------------------------------------------------
  #
  # Assign the resulting data frame to:
  #
  #   out[["observation_period"]]
  #
  # This table supports subsequent data quality assessment,
  # cohort construction and longitudinal research.
  
  result
  
})