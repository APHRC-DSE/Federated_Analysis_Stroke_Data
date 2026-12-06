# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 08: PROCEDURE_OCCURRENCE
# ============================================================
#
# Purpose:
# Transform recorded clinical procedures and interventions
# into standardized OMOP procedure occurrence records.
#
# Source table:
#   procedures.csv
#
# Vocabulary mapping:
#   Procedures_usagi.csv
#
# Target table:
#   OMOP CDM PROCEDURE_OCCURRENCE
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   PROCEDURE_OCCURRENCE section, pages 14-16.
#
# Dependencies:
#   Transformation 03: PERSON
#   Transformation 04: VISIT_OCCURRENCE
#   Approved Usagi procedure vocabulary mappings
#   Existing ETL helper functions
#
# Expected output:
#   One PROCEDURE_OCCURRENCE record per prepared
#   source procedure record.
#
# ============================================================


# ============================================================
# 1. TRANSFORMATION: SOURCE DATA TO OMOP PROCEDURE_OCCURRENCE
# ============================================================
#
# local() isolates temporary variables from the shared
# ETL environment.
#
# This prevents temporary variables from interfering with
# other transformation scripts.

out[["procedure_occurrence"]] <- local({
  
  
  # ----------------------------------------------------------
  # 1.1 Retrieve the source procedure records
  # ----------------------------------------------------------
  #
  # The prepared procedures.csv table contains clinical
  # interventions recorded for KIU Stroke patients.
  #
  # The current source contains three types of procedures:
  #
  #   - Oxygen therapy.
  #   - Nasogastric tube.
  #   - Urinary catheter.
  #
  # Each source row represents one recorded procedure.
  #
  # No additional filtering, aggregation or deduplication
  # is performed during this transformation.
  
  x <- src$procedures
  
  
  # ==========================================================
  # 2. CONSTRUCT THE OMOP PROCEDURE_OCCURRENCE TABLE
  # ==========================================================
  #
  # Combine patient identifiers, visit identifiers,
  # standardized procedure concepts, procedure dates
  # and original source procedure descriptions.
  
  result <- data.frame(
    
    
    # --------------------------------------------------------
    # 2.1 PERSON_ID AND VISIT_OCCURRENCE_ID
    # --------------------------------------------------------
    #
    # Use the existing ref() helper function to retrieve
    # the standardized patient and visit identifiers.
    #
    # PERSON_ID:
    #   Links the procedure to the corresponding patient
    #   in the PERSON table.
    #
    # VISIT_OCCURRENCE_ID:
    #   Links the procedure to the corresponding hospital
    #   admission in the VISIT_OCCURRENCE table.
    #
    # The current KIU source design assumes one admission
    # per patient.
    #
    # This establishes referential integrity between
    # the procedure and its clinical context.
    
    ref(x),
    
    
    # --------------------------------------------------------
    # 2.2 PROCEDURE_OCCURRENCE_ID
    # --------------------------------------------------------
    #
    # Generate a sequential identifier for each recorded
    # procedure.
    #
    # This identifier becomes the primary key of the
    # PROCEDURE_OCCURRENCE table.
    #
    # Each procedure receives a unique identifier,
    # even when multiple procedures belong to the same
    # patient or hospital admission.
    
    procedure_occurrence_id = ids(x),
    
    
    # --------------------------------------------------------
    # 2.3 PROCEDURE_CONCEPT_ID
    # --------------------------------------------------------
    #
    # Translate the KIU-specific procedure source_code
    # into a standardized OMOP procedure concept.
    #
    # Use the approved Usagi mapping file:
    #
    #   Procedures_usagi.csv
    #
    # The mapping document specifies SNOMED Procedure
    # concepts for these clinical interventions.
    #
    # The existing map() helper retrieves the approved
    # standardized concept identifier associated with
    # each source_code.
    #
    # According to the mapping document, procedures
    # without an approved mapping should receive
    # concept ID 0.
    #
    # The actual handling of unmatched source codes
    # remains controlled by the existing map() helper.
    
    procedure_concept_id = map(
      "Procedures_usagi.csv",
      x$source_code
    ),
    
    
    # --------------------------------------------------------
    # 2.4 PROCEDURE_DATE
    # --------------------------------------------------------
    #
    # Retrieve the prepared procedure_date from the
    # source procedure table.
    #
    # Convert the source value into R Date format.
    #
    # According to the mapping document, the exact date
    # on which each procedure was performed is unavailable.
    #
    # Therefore, the admission date was assigned as the
    # procedure date during source preparation.
    #
    # IMPORTANT:
    # This date is a project-specific proxy and does not
    # necessarily represent the actual date on which
    # the procedure was performed.
    #
    # No additional date imputation is performed here.
    
    procedure_date = date(
      x$procedure_date
    ),
    
    
    # --------------------------------------------------------
    # 2.5 PROCEDURE_TYPE_CONCEPT_ID
    # --------------------------------------------------------
    #
    # Describe the provenance of the procedure information.
    #
    # Concept ID:
    #   32809
    #
    # Concept name:
    #   Case Report Form
    #
    # The procedure information was abstracted from
    # patient records into the KoBo case report form.
    #
    # Assign the same provenance concept to every
    # procedure record.
    #
    # The constant() helper generates a vector with
    # one value for each source record.
    
    procedure_type_concept_id = constant(
      32809L,
      nrow(x)
    ),
    
    
    # --------------------------------------------------------
    # 2.6 PROCEDURE_SOURCE_VALUE
    # --------------------------------------------------------
    #
    # Preserve the readable procedure description from
    # the prepared source table.
    #
    # Examples:
    #
    #   Oxygen therapy
    #   Nasogastric tube
    #   Urinary catheter
    #
    # This field allows reviewers to compare the source
    # procedure description with its standardized OMOP
    # concept.
    #
    # The value is copied directly without modification.
    
    procedure_source_value = x$procedure,
    
    
    # --------------------------------------------------------
    # 2.7 PROCEDURE_SOURCE_CONCEPT_ID
    # --------------------------------------------------------
    #
    # The original KIU source does not contain recognized
    # SNOMED, CPT or other procedure vocabulary codes.
    #
    # The KIU source_code values were generated to support
    # the Usagi mapping process.
    #
    # They are not original standardized vocabulary
    # concept identifiers.
    #
    # Therefore, assign concept ID 0 according to the
    # mapping document.
    
    procedure_source_concept_id = constant(
      0L,
      nrow(x)
    )
    
  )
  
  
  # ==========================================================
  # 3. RETURN THE TRANSFORMED PROCEDURE_OCCURRENCE TABLE
  # ==========================================================
  #
  # Return the standardized procedure data frame.
  #
  # The result is assigned to:
  #
  #   out[["procedure_occurrence"]]
  #
  # The table will subsequently undergo:
  #
  #   - Structural validation.
  #   - Source-to-target reconciliation.
  #   - CSV export.
  #   - PostgreSQL database loading.
  #   - Achilles characterization.
  #   - Data Quality Dashboard assessment.
  #
  # Optional OMOP fields that are unavailable in the
  # source are omitted and remain NULL in PostgreSQL.
  #
  # No unsupported clinical information is fabricated.
  
  result
  
})