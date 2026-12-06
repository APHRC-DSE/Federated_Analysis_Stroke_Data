# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 06: CONDITION_OCCURRENCE
# ============================================================
#
# Purpose:
# Transform recorded diagnoses, comorbidities, complications
# and presenting symptoms into standardized OMOP conditions.
#
# Source tables:
#   conditions.csv
#   symptoms.csv
#
# Vocabulary mapping:
#   Conditions_symptoms_usagi.csv
#
# Target tables:
#   CONDITION_OCCURRENCE
#   OBSERVATION (redirected symptoms only)
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   CONDITION_OCCURRENCE section, pages 8-12.
#
# Dependencies:
#   Transformation 03: PERSON
#   Transformation 04: VISIT_OCCURRENCE
#   Approved Usagi vocabulary mappings
#   Existing ETL helper functions
#
# Downstream dependency:
#   Transformation 10: OBSERVATION
#
# Expected output:
#   One CONDITION_OCCURRENCE record per eligible condition
#   or symptom mapped to the Condition domain.
#
#   Symptoms mapped to the Observation domain are retained
#   separately for the subsequent OBSERVATION transformation.
#
# ============================================================


# ============================================================
# 1. TRANSFORMATION: SOURCE DATA TO OMOP CONDITION_OCCURRENCE
# ============================================================
#
# local() isolates temporary variables from the shared
# ETL environment.
#
# The transformation returns two objects:
#
#   table      : Standardized CONDITION_OCCURRENCE records.
#   redirected : Symptoms belonging to the Observation domain.
#
# Both objects must be retained for subsequent processing.

condition_result <- local({
  
  
  # ----------------------------------------------------------
  # 1.1 Identify the approved vocabulary mapping file
  # ----------------------------------------------------------
  #
  # This Usagi mapping file contains the approved mappings
  # between KIU source codes and standardized OMOP concepts.
  #
  # It is used to retrieve:
  #
  #   - Standard concept identifiers.
  #   - OMOP domain identifiers.
  #
  # The domain determines the appropriate target table.
  
  f <- "Conditions_symptoms_usagi.csv"
  
  
  # ----------------------------------------------------------
  # 1.2 Retrieve the source clinical records
  # ----------------------------------------------------------
  #
  # conditions.csv contains:
  #   - Stroke diagnoses and stroke types.
  #   - Recorded comorbidities.
  #   - Recorded complications.
  #
  # symptoms.csv contains:
  #   - Recorded presenting symptoms.
  #
  # Both source tables have already been prepared during
  # the source data preparation stage.
  
  a <- src$conditions
  
  b <- src$symptoms
  
  
  # ----------------------------------------------------------
  # 1.3 Validate positive condition records
  # ----------------------------------------------------------
  #
  # CONDITION_OCCURRENCE represents conditions that have
  # occurred or have been recorded as present.
  #
  # Under the current mapping design, ordinary condition
  # records must have a source value of:
  #
  #   Yes
  #   Positive
  #
  # Stroke type is an exception because its source value
  # describes the type of stroke rather than a Yes/No answer.
  #
  # This validation does not remove negative records.
  # It stops the transformation if unexpected records
  # are found in the prepared conditions source table.
  
  fail(
    all(
      a$source_value %in% c("Yes", "Positive") |
        a$source_column == "Stroke type"
    ),
    "Unexpected negative condition"
  )
  
  
  # ----------------------------------------------------------
  # 1.4 Retrieve the OMOP domain of each symptom
  # ----------------------------------------------------------
  #
  # Not every clinical symptom belongs to the OMOP
  # Condition domain.
  #
  # Some symptoms may be mapped to standardized concepts
  # belonging to the Observation domain.
  #
  # Use the approved Usagi mapping to retrieve domainId
  # for each symptom source_code.
  #
  # The returned domain vector corresponds to the rows
  # of the symptoms source table.
  
  dom <- map(
    f,
    b$source_code,
    field = "domainId"
  )
  
  
  # ----------------------------------------------------------
  # 1.5 Validate the mapped symptom domains
  # ----------------------------------------------------------
  #
  # Under the current KIU mapping design, symptoms may
  # belong to either:
  #
  #   Condition
  #   Observation
  #
  # Stop the transformation if a symptom has a missing
  # or unexpected domain.
  #
  # This prevents records from being silently assigned
  # to an inappropriate OMOP target table.
  
  fail(
    all(dom %in% c("Condition", "Observation")),
    "Unexpected symptom domain"
  )
  
  
  # ----------------------------------------------------------
  # 1.6 Redirect Observation-domain symptoms
  # ----------------------------------------------------------
  #
  # Identify symptoms whose standardized concepts belong
  # to the Observation domain.
  #
  # Preserve these records in their original source format.
  #
  # They are not deleted or discarded. Instead, they will
  # be transformed later by:
  #
  #   10_observation.R
  #
  # drop = FALSE ensures that the result remains a
  # data frame, including when no records are selected.
  
  redirected <- b[
    dom == "Observation",
    ,
    drop = FALSE
  ]
  
  
  # ----------------------------------------------------------
  # 1.7 Retain Condition-domain symptoms
  # ----------------------------------------------------------
  #
  # Keep only symptoms whose standardized concepts belong
  # to the Condition domain.
  #
  # These records will be combined with diagnoses,
  # comorbidities and complications from conditions.csv.
  
  b <- b[
    dom == "Condition",
  ]
  
  
  # ----------------------------------------------------------
  # 1.8 Validate the domains of ordinary conditions
  # ----------------------------------------------------------
  #
  # All records in conditions.csv are expected to map
  # to concepts belonging to the Condition domain.
  #
  # Retrieve the mapped domain for each source condition
  # and verify that it is Condition.
  #
  # Unlike symptoms, ordinary conditions are not
  # automatically redirected by this implementation.
  #
  # Unexpected domains require review of the approved
  # vocabulary mappings before processing continues.
  
  fail(
    all(
      map(
        f,
        a$source_code,
        field = "domainId"
      ) == "Condition"
    ),
    "Unexpected condition domain"
  )
  
  
  # ==========================================================
  # 2. DEFINE A REUSABLE CONDITION TRANSFORMATION FUNCTION
  # ==========================================================
  #
  # conditions.csv and symptoms.csv have similar structures,
  # but their clinical label and date columns differ.
  #
  # Instead of writing two separate transformations,
  # define a reusable function that accepts either table.
  #
  # Function arguments:
  #
  #   x      : Source data frame.
  #   label  : Name of the source clinical label column.
  #   dt     : Name of the source clinical date column.
  #   status : Vector of condition status concept IDs.
  #
  # The function returns a standardized data frame that
  # can be combined with other CONDITION_OCCURRENCE records.
  
  make <- function(x, label, dt, status) {
    
    
    # --------------------------------------------------------
    # 2.1 Determine the number of source records
    # --------------------------------------------------------
    
    n <- nrow(x)
    
    
    # --------------------------------------------------------
    # 2.2 Construct standardized condition records
    # --------------------------------------------------------
    
    data.frame(
      
      # ------------------------------------------------------
      # PERSON_ID AND VISIT_OCCURRENCE_ID
      # ------------------------------------------------------
      # Use the existing ref() helper function to retrieve
      # the standardized patient and visit identifiers.
      #
      # This links every clinical condition to the correct
      # patient and corresponding hospital admission.
      #
      # The current project assumes one admission per patient.
      
      ref(x),
      
      
      # ------------------------------------------------------
      # CONDITION_CONCEPT_ID
      # ------------------------------------------------------
      # Look up the source_code in the approved Usagi
      # mapping file.
      #
      # The mapping translates KIU-specific clinical codes
      # into standardized OMOP concept identifiers.
      #
      # The existing map() helper determines how approved
      # mappings and unmatched source codes are handled.
      
      condition_concept_id = map(
        f,
        x$source_code
      ),
      
      
      # ------------------------------------------------------
      # CONDITION_START_DATE
      # ------------------------------------------------------
      # Retrieve the appropriate clinical date:
      #
      #   conditions.csv -> condition_date
      #   symptoms.csv   -> symptom_date
      #
      # x[[dt]] allows the column to be selected dynamically.
      #
      # Convert the selected values into R Date format.
      #
      # Diagnosis/onset dates and admission-date fallbacks
      # have already been determined during source preparation.
      
      condition_start_date = date(
        x[[dt]]
      ),
      
      
      # ------------------------------------------------------
      # CONDITION_TYPE_CONCEPT_ID
      # ------------------------------------------------------
      # Describe the provenance of the clinical information.
      #
      # Concept ID: 32809
      # Concept name: Case Report Form
      #
      # The information was abstracted from patient records
      # into a case report form.
      #
      # constant() generates a vector of the required length.
      
      condition_type_concept_id = constant(
        32809L,
        n
      ),
      
      
      # ------------------------------------------------------
      # CONDITION_STATUS_CONCEPT_ID
      # ------------------------------------------------------
      # Describe the status of the recorded diagnosis.
      #
      # Stroke type records receive the concept representing
      # Primary diagnosis.
      #
      # Other conditions and symptoms receive NA because
      # their diagnostic status is not explicitly assigned
      # under the current mapping design.
      
      condition_status_concept_id = status,
      
      
      # ------------------------------------------------------
      # CONDITION_SOURCE_VALUE
      # ------------------------------------------------------
      # Preserve the original readable clinical label.
      #
      #   conditions.csv -> condition
      #   symptoms.csv   -> symptom
      #
      # This supports clinical review and source-to-target
      # traceability.
      
      condition_source_value = x[[label]],
      
      
      # ------------------------------------------------------
      # CONDITION_SOURCE_CONCEPT_ID
      # ------------------------------------------------------
      # The original source does not contain recognized
      # clinical vocabulary concept identifiers.
      #
      # The KIU source_code values were generated for the
      # mapping process and are not original SNOMED or ICD
      # concept identifiers.
      #
      # Assign concept ID 0 according to the mapping design.
      
      condition_source_concept_id = constant(
        0L,
        n
      )
      
    )
    
  }
  
  
  # ==========================================================
  # 3. TRANSFORM DIAGNOSES, COMORBIDITIES AND COMPLICATIONS
  # ==========================================================
  
  
  # ----------------------------------------------------------
  # 3.1 Initialize condition status values
  # ----------------------------------------------------------
  #
  # Diagnostic status is not explicitly available for
  # every recorded condition.
  #
  # Initialize the status of every condition as a
  # missing integer value.
  #
  # This avoids assigning unsupported diagnostic statuses.
  
  s <- rep(
    NA_integer_,
    nrow(a)
  )
  
  
  # ----------------------------------------------------------
  # 3.2 Identify primary stroke diagnoses
  # ----------------------------------------------------------
  #
  # Stroke is the primary clinical condition of interest
  # in the KIU Stroke study.
  #
  # Identify records originating from the Stroke type
  # source column.
  #
  # According to the mapping document, these records
  # should receive the Condition Status concept:
  #
  #   Primary diagnosis
  #
  # Retrieve the concept identifier using the existing
  # concept() helper function.
  #
  # Do not introduce a new hard-coded identifier here.
  
  if (any(a$source_column == "Stroke type")) {
    
    s[a$source_column == "Stroke type"] <-
      concept("Primary diagnosis")
    
  }
  
  
  # ----------------------------------------------------------
  # 3.3 Transform the ordinary condition records
  # ----------------------------------------------------------
  #
  # Apply the reusable make() function to conditions.csv.
  #
  # Use:
  #   condition      as the clinical label.
  #   condition_date as the clinical event date.
  #   s              as the condition status vector.
  
  transformed_conditions <- make(
    a,
    "condition",
    "condition_date",
    s
  )
  
  
  # ==========================================================
  # 4. TRANSFORM CONDITION-DOMAIN SYMPTOMS
  # ==========================================================
  
  
  # ----------------------------------------------------------
  # 4.1 Initialize symptom diagnostic status
  # ----------------------------------------------------------
  #
  # Presenting symptoms do not have an explicitly assigned
  # primary or secondary diagnosis status in the source.
  #
  # Therefore, leave condition_status_concept_id missing
  # for these records.
  
  symptom_status <- rep(
    NA_integer_,
    nrow(b)
  )
  
  
  # ----------------------------------------------------------
  # 4.2 Transform eligible symptom records
  # ----------------------------------------------------------
  #
  # Apply the same reusable transformation function to
  # symptoms belonging to the Condition domain.
  #
  # Use:
  #   symptom      as the clinical label.
  #   symptom_date as the clinical event date.
  #
  # Observation-domain symptoms have already been
  # separated and are not included here.
  
  transformed_symptoms <- make(
    b,
    "symptom",
    "symptom_date",
    symptom_status
  )
  
  
  # ==========================================================
  # 5. CONSOLIDATE THE STANDARDIZED CONDITION RECORDS
  # ==========================================================
  
  
  # ----------------------------------------------------------
  # 5.1 Combine the two transformed source tables
  # ----------------------------------------------------------
  #
  # Both transformed data frames now have the same
  # standardized OMOP column structure.
  #
  # Use rbind() to combine them vertically.
  #
  # Preserve the original processing order:
  #
  #   1. Diagnoses, comorbidities and complications.
  #   2. Condition-domain symptoms.
  #
  # No additional deduplication is performed because
  # the current mapping specifies one target record
  # per eligible source record.
  
  y <- rbind(
    transformed_conditions,
    transformed_symptoms
  )
  
  
  # ----------------------------------------------------------
  # 5.2 Generate unique condition occurrence identifiers
  # ----------------------------------------------------------
  #
  # Generate identifiers only after combining both
  # transformed source tables.
  #
  # This ensures that condition_occurrence_id runs
  # continuously across all diagnoses and symptoms.
  #
  # Generating identifiers separately before combining
  # the tables could create duplicate primary keys.
  
  y$condition_occurrence_id <- ids(y)
  
  
  # ==========================================================
  # 6. RETURN BOTH TRANSFORMATION OUTPUTS
  # ==========================================================
  #
  # Return the standardized CONDITION_OCCURRENCE table
  # together with the original symptom records that must
  # be transformed into OBSERVATION.
  #
  # Keeping both outputs ensures that domain-based routing
  # does not result in the loss of clinical information.
  
  list(
    table = y,
    redirected = redirected
  )
  
})


# ============================================================
# 7. REGISTER OUTPUTS IN THE SHARED ETL ENVIRONMENT
# ============================================================


# ------------------------------------------------------------
# 7.1 Register the standardized CONDITION_OCCURRENCE table
# ------------------------------------------------------------
#
# This table will subsequently be validated, exported
# and loaded into the PostgreSQL OMOP database.

out[["condition_occurrence"]] <- condition_result$table


# ------------------------------------------------------------
# 7.2 Register the redirected symptom records
# ------------------------------------------------------------
#
# Preserve these records in the shared ETL environment.
#
# Transformation 10 (OBSERVATION) will use this object
# to create standardized observation records.
#
# IMPORTANT:
# Do not rename or remove this object without updating
# the downstream OBSERVATION transformation.

redirected <- condition_result$redirected