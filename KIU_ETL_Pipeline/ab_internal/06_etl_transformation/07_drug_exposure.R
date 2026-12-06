# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 07: DRUG_EXPOSURE
# ============================================================
#
# Purpose:
# Transform recorded medication information into standardized
# OMOP drug exposure records.
#
# Source table:
#   drugs.csv
#
# Vocabulary mapping:
#   Drugs_usagi_final_2026-11-25.csv
#
# Target table:
#   OMOP CDM DRUG_EXPOSURE
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   DRUG_EXPOSURE section, pages 12-14.
#
# Dependencies:
#   Transformation 03: PERSON
#   Transformation 04: VISIT_OCCURRENCE
#   Approved Usagi drug vocabulary mappings
#   Existing ETL helper functions
#   ETL execution mode configuration
#
# Downstream dependencies:
#   Transformation 12: DRUG_ERA
#   Transformation 14: DOSE_ERA (future implementation)
#
# Expected output:
#   One DRUG_EXPOSURE record per prepared medication record.
#
# ============================================================


# ============================================================
# 1. TRANSFORMATION: SOURCE DATA TO OMOP DRUG_EXPOSURE
# ============================================================
#
# local() isolates temporary variables from the shared
# ETL environment, preventing accidental interference
# with other transformation scripts.

out[["drug_exposure"]] <- local({
  
  
  # ----------------------------------------------------------
  # 1.1 Retrieve the source medication records
  # ----------------------------------------------------------
  #
  # The prepared drugs.csv table contains medication
  # information abstracted from the KIU patient records.
  #
  # Each row represents a medication ingredient associated
  # with a patient's hospital admission.
  #
  # Combination products may already have been separated
  # into their individual ingredients during source
  # data preparation.
  #
  # No additional ingredient splitting is performed here.
  
  x <- src$drugs
  
  
  # ----------------------------------------------------------
  # 1.2 Define standard administration route concepts
  # ----------------------------------------------------------
  #
  # The mapping document specifies standardized OMOP
  # concept identifiers for four common administration
  # routes.
  #
  #   Oral          : 4132161
  #   Intravenous   : 4171047
  #   Intramuscular : 4302612
  #   Subcutaneous  : 4142048
  #
  # Create a named vector that acts as a lookup dictionary.
  #
  # The names represent normalized source routes.
  # The values represent standardized OMOP concept IDs.
  
  routes <- c(
    oral          = 4132161L,
    intravenous   = 4171047L,
    intramuscular = 4302612L,
    subcutaneous  = 4142048L
  )
  
  
  # ----------------------------------------------------------
  # 1.3 Normalize the source administration routes
  # ----------------------------------------------------------
  #
  # route_for_cdm contains the route selected during
  # source preparation and pharmacy review.
  #
  # The selected route may originate from:
  #
  #   - Explicitly recorded administration instructions.
  #   - Agreed pharmacy interpretation rules.
  #   - Missing or unknown route information.
  #
  # Normalize the values by:
  #
  #   1. Removing leading and trailing whitespace.
  #   2. Converting text to lowercase.
  #
  # Example:
  #
  #   " Oral "      -> "oral"
  #   "INTRAVENOUS" -> "intravenous"
  #
  # This prevents differences in capitalization or
  # whitespace from affecting the route lookup.
  
  r <- tolower(
    trimws(x$route_for_cdm)
  )
  
  
  # ----------------------------------------------------------
  # 1.4 Handle records containing multiple routes
  # ----------------------------------------------------------
  #
  # Some source medication records may contain more
  # than one administration route.
  #
  # According to the current mapping document, retain
  # the first route when multiple routes are recorded.
  #
  # The regular expression identifies the first:
  #
  #   comma     ,
  #   semicolon ;
  #   slash     /
  #
  # Everything from that separator onward is removed.
  #
  # Examples:
  #
  #   "oral,intravenous" -> "oral"
  #   "oral;intravenous" -> "oral"
  #   "oral/intravenous" -> "oral"
  #
  # This is a project-specific mapping decision.
  # It does not create multiple drug exposure records.
  
  r <- sub(
    "[,;/].*$",
    "",
    r
  )
  
  
  # ----------------------------------------------------------
  # 1.5 Map the four common administration routes
  # ----------------------------------------------------------
  #
  # Use the normalized route values to retrieve their
  # corresponding concept IDs from the named vector.
  #
  # unname() removes the names attached to the resulting
  # vector, retaining only the concept identifiers.
  #
  # Routes not present in the predefined dictionary
  # initially receive NA.
  
  rc <- unname(
    routes[r]
  )
  
  
  # ----------------------------------------------------------
  # 1.6 Handle missing administration routes
  # ----------------------------------------------------------
  #
  # If the normalized source route is missing, assign
  # concept ID 0.
  #
  # Concept 0 indicates that no standardized concept
  # has been assigned.
  #
  # Do not infer an administration route when the
  # prepared source route is genuinely missing.
  
  rc[is.na(r)] <- 0L
  
  
  # ----------------------------------------------------------
  # 1.7 Resolve other administration routes
  # ----------------------------------------------------------
  #
  # The predefined dictionary covers the four most
  # common administration routes.
  #
  # Other routes may include:
  #
  #   - Nasal
  #   - Inhalation
  #   - Sublingual
  #   - Ophthalmic
  #
  # Identify distinct, non-missing routes that have
  # not yet received a concept identifier.
  #
  # Use the existing concept() helper function to
  # resolve each remaining route.
  #
  # Looking up unique routes avoids repeatedly resolving
  # the same route for multiple medication records.
  #
  # The behaviour for unresolved concepts remains
  # controlled by the existing concept() helper.
  
  for (k in unique(r[!is.na(r) & is.na(rc)])) {
    
    rc[r %in% k] <- concept(k)
    
  }
  
  
  # ==========================================================
  # 2. SOURCE VALUE LENGTH MANAGEMENT AND AUDIT TRAIL
  # ==========================================================
  #
  # The official OMOP DRUG_EXPOSURE table defines
  # drug_source_value as VARCHAR(50).
  #
  # Source medication names exceeding this limit require
  # controlled handling before database loading.
  
  
  # ----------------------------------------------------------
  # 2.1 Identify source medication values exceeding 50
  #     characters
  # ----------------------------------------------------------
  #
  # written_as contains the medication name as recorded
  # in the prepared source data.
  #
  # nchar() calculates the number of characters.
  #
  # which() returns the row positions of records whose
  # source medication names exceed the OMOP field limit.
  #
  # These row positions correspond to the sequential
  # exposure identifiers under the current transformation.
  
  long <- which(
    nchar(x$written_as) > 50
  )
  
  
  # ----------------------------------------------------------
  # 2.2 Create an audit trail for long source values
  # ----------------------------------------------------------
  #
  # If any medication names exceed the permitted length,
  # preserve both:
  #
  #   - The complete original source value.
  #   - The proposed shortened value.
  #
  # This prevents the original information from being
  # silently lost during development.
  #
  # The audit report is written to:
  #
  # ac_data/reports/source_value_corrections/
  # drug_source_values.csv
  
  if (length(long)) {
    
    
    # Create the audit directory if it does not exist.
    
    dir.create(
      "ac_data/reports/source_value_corrections",
      recursive = TRUE,
      showWarnings = FALSE
    )
    
    
    # Record the original and proposed stored values.
    
    write.csv(
      
      data.frame(
        
        drug_exposure_id = long,
        
        original = x$written_as[long],
        
        stored = substr(
          x$written_as[long],
          1,
          50
        )
        
      ),
      
      "ac_data/reports/source_value_corrections/drug_source_values.csv",
      
      row.names = FALSE
      
    )
    
    
    # --------------------------------------------------------
    # 2.3 Apply the development-mode restriction
    # --------------------------------------------------------
    #
    # Automatic truncation is permitted only during
    # development under the existing pipeline rules.
    #
    # In production, long medication source values require
    # approved abbreviations or another agreed solution.
    #
    # If the pipeline is not running in development mode,
    # stop the transformation after generating the audit.
    #
    # This prevents unapproved source-value truncation
    # during production processing.
    
    fail(
      mode == "development",
      "Long drug source values require approved production abbreviations"
    )
    
  }
  
  
  # ==========================================================
  # 3. CONSTRUCT THE OMOP DRUG_EXPOSURE TABLE
  # ==========================================================
  #
  # Combine standardized identifiers, drug concepts,
  # exposure dates, administration routes and original
  # medication instructions.
  
  
  result <- data.frame(
    
    
    # --------------------------------------------------------
    # 3.1 PERSON_ID AND VISIT_OCCURRENCE_ID
    # --------------------------------------------------------
    #
    # Use the existing ref() helper function to retrieve
    # the standardized patient and visit identifiers.
    #
    # This establishes the relationships between:
    #
    #   DRUG_EXPOSURE and PERSON
    #   DRUG_EXPOSURE and VISIT_OCCURRENCE
    #
    # The current source design assumes one admission
    # per patient.
    
    ref(x),
    
    
    # --------------------------------------------------------
    # 3.2 DRUG_EXPOSURE_ID
    # --------------------------------------------------------
    #
    # Generate a sequential identifier for every
    # medication exposure record.
    #
    # This becomes the primary key of DRUG_EXPOSURE.
    #
    # Multiple drug exposure records may belong to the
    # same patient and the same hospital admission.
    
    drug_exposure_id = ids(x),
    
    
    # --------------------------------------------------------
    # 3.3 DRUG_CONCEPT_ID
    # --------------------------------------------------------
    #
    # Translate the KIU medication source_code into a
    # standardized OMOP drug concept.
    #
    # Use the approved Usagi mapping file:
    #
    #   Drugs_usagi_final_2026-11-25.csv
    #
    # The mappings primarily represent RxNorm and
    # RxNorm Extension ingredients.
    #
    # The existing map() helper controls concept lookup
    # and the handling of unmapped source codes.
    #
    # The mapping document intentionally assigns concept
    # 0 to certain medications whose specific ingredient
    # or type could not be established, such as unspecified
    # insulin and unspecified intravenous fluids.
    
    drug_concept_id = map(
      "Drugs_usagi_final_2026-11-25.csv",
      x$source_code
    ),
    
    
    # --------------------------------------------------------
    # 3.4 DRUG_EXPOSURE_START_DATE
    # --------------------------------------------------------
    #
    # The source medication list does not consistently
    # provide an individual start date for every drug.
    #
    # According to the current mapping design, medication
    # exposure is assumed to begin on the admission date.
    #
    # Convert admission_date into R Date format.
    #
    # IMPORTANT:
    # This is a project-specific proxy, not necessarily
    # the actual date on which the first dose was given.
    
    drug_exposure_start_date = date(
      x$admission_date
    ),
    
    
    # --------------------------------------------------------
    # 3.5 DRUG_EXPOSURE_END_DATE
    # --------------------------------------------------------
    #
    # Individual medication stop dates are not consistently
    # recorded in the original source.
    #
    # The prepared end_date represents the relevant:
    #
    #   - Discharge date.
    #   - Death date.
    #   - Last contact date for lost-to-follow-up patients.
    #
    # The source preparation stage has already determined
    # this date according to the mapping rules.
    #
    # Copy and convert the prepared date without
    # recalculating it here.
    #
    # IMPORTANT:
    # This is an assumed exposure end date and does not
    # establish continuous medication administration.
    
    drug_exposure_end_date = date(
      x$end_date
    ),
    
    
    # --------------------------------------------------------
    # 3.6 DRUG_TYPE_CONCEPT_ID
    # --------------------------------------------------------
    #
    # Describe the provenance of the medication information.
    #
    # Concept ID: 32809
    # Concept name: Case Report Form
    #
    # The medication information was abstracted from
    # patient records into the KoBo case report form.
    #
    # Assign the same provenance concept to every
    # medication exposure record.
    
    drug_type_concept_id = constant(
      32809L,
      nrow(x)
    ),
    
    
    # --------------------------------------------------------
    # 3.7 SIG
    # --------------------------------------------------------
    #
    # Preserve the original medication instructions.
    #
    # The sig field may contain information about:
    #
    #   - Medication name.
    #   - Dose.
    #   - Dose unit.
    #   - Administration route.
    #   - Administration frequency.
    #   - Treatment duration.
    #
    # Example:
    #
    #   "p.o clopidogrel 75 mg o.d"
    #
    # Retain the source text without attempting to
    # automatically parse or infer dosage information.
    #
    # This supports future medication and dosage review.
    
    sig = x$sig,
    
    
    # --------------------------------------------------------
    # 3.8 ROUTE_CONCEPT_ID
    # --------------------------------------------------------
    #
    # Assign the standardized administration route
    # concepts derived in Section 1.
    #
    # The concept may originate from:
    #
    #   - The predefined route dictionary.
    #   - The existing concept() lookup function.
    #   - Concept 0 for a missing source route.
    
    route_concept_id = rc,
    
    
    # --------------------------------------------------------
    # 3.9 DRUG_SOURCE_VALUE
    # --------------------------------------------------------
    #
    # Preserve the medication name as recorded in the
    # prepared source data.
    #
    # OMOP restricts this field to 50 characters.
    #
    # substr() retains the first 50 characters.
    #
    # Values exceeding the limit have already been
    # documented in the audit report.
    #
    # Production processing stops before this step if
    # an unapproved long source value is encountered.
    
    drug_source_value = substr(
      x$written_as,
      1,
      50
    ),
    
    
    # --------------------------------------------------------
    # 3.10 DRUG_SOURCE_CONCEPT_ID
    # --------------------------------------------------------
    #
    # The original KIU medication records do not contain
    # recognized RxNorm or other clinical vocabulary codes.
    #
    # The KIU source_code values were created to support
    # the vocabulary mapping process.
    #
    # Therefore, assign concept ID 0 according to the
    # current mapping design.
    
    drug_source_concept_id = constant(
      0L,
      nrow(x)
    ),
    
    
    # --------------------------------------------------------
    # 3.11 ROUTE_SOURCE_VALUE
    # --------------------------------------------------------
    #
    # Preserve the original administration route
    # information from the prepared source data.
    #
    # Unlike route_for_cdm, route_source_value represents
    # the route as originally recorded.
    #
    # This allows reviewers to compare the original
    # source route with the standardized route concept.
    
    route_source_value = x$route_source_value
    
  )
  
  
  # ==========================================================
  # 4. RETURN THE TRANSFORMED DRUG_EXPOSURE TABLE
  # ==========================================================
  #
  # Assign the resulting data frame to:
  #
  #   out[["drug_exposure"]]
  #
  # The table will subsequently undergo:
  #
  #   - Structural validation.
  #   - Source-to-target reconciliation.
  #   - CSV export.
  #   - PostgreSQL database loading.
  #   - Drug era generation within the ETL.
  #   - Data quality assessment.
  #
  # Optional OMOP fields unavailable in the source are
  # omitted and remain NULL in the database.
  
  result
  
})