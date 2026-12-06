# ============================================================
# KIU OMOP ETL — 09 measurement
# OMOP CDM v5.4
#
# Transform vital signs and laboratory results.
# Apply controlled source-value abbreviations.
# Preserve original descriptions in an audit report.
#
# Temporary variables are isolated from the shared
# ETL environment.
# ============================================================

out[["measurement"]] <- local({
  
  # ==========================================================
  # 1. VITAL SIGNS
  # ==========================================================
  
  x <- src$vital_signs
  n <- nrow(x)
  
  u <- c(
    "mm[Hg]" = "KIU_VUNIT_MMHG",
    "/min"   = "KIU_VUNIT_PER_MIN",
    "Cel"    = "KIU_VUNIT_CEL",
    "%"      = "KIU_VUNIT_PERCENT",
    "{score}" = "KIU_VUNIT_SCORE"
  )
  
  uc <- lookup(
    x$unit_ucum,
    names(u),
    unname(u)
  )
  
  a <- data.frame(
    
    ref(x),
    
    measurement_concept_id =
      map("Vitals_usagi.csv", x$source_code),
    
    measurement_date =
      date(x$measurement_date),
    
    measurement_datetime =
      rep(NA_character_, n),
    
    measurement_type_concept_id =
      constant(32809L, n),
    
    operator_concept_id =
      rep(NA_integer_, n),
    
    value_as_number =
      num(x$value_as_number),
    
    value_as_concept_id =
      rep(NA_integer_, n),
    
    unit_concept_id =
      map("Vital_units_usagi.csv", uc),
    
    range_low =
      rep(NA_real_, n),
    
    range_high =
      rep(NA_real_, n),
    
    measurement_source_value =
      x$measurement,
    
    measurement_source_concept_id =
      constant(0L, n),
    
    unit_source_value =
      x$unit_ucum,
    
    value_source_value =
      x$value_as_number
  )
  
  # ==========================================================
  # 2. LABORATORY RESULTS
  # ==========================================================
  
  x <- src$lab_results
  n <- nrow(x)
  
  v <- num(x$value_as_number)
  
  numeric <- !is.na(v)
  
  uc <- rep(NA_character_, n)
  
  uc[numeric] <- lookup(
    x$source_code[numeric],
    units$source_code,
    units$unit_code
  )
  
  answer <- rep(NA_integer_, n)
  
  text <- !numeric & !is.na(x$value)
  
  answer[text] <- map(
    "lab_values.csv",
    x$value[text],
    key = "sourceName"
  )
  
  fail(
    !any(answer[text] == 0),
    paste(
      "Unparsed numeric or complex laboratory result:",
      "local review required"
    )
  )
  
  # ----------------------------------------------------------
  # Laboratory operators
  # ----------------------------------------------------------
  
  op <- rep(NA_integer_, n)
  
  for (k in c("<", ">")) {
    
    i <- which(startsWith(x$value, k))
    
    if (length(i)) {
      
      op[i] <- concept(
        if (k == "<") "less than" else "greater than"
      )
    }
  }
  
  fail(
    !any(
      grepl("^\\s*[<>]=", x$value),
      na.rm = TRUE
    ),
    "Unsupported inclusive operator"
  )
  
  # ----------------------------------------------------------
  # Construct laboratory measurement records
  # ----------------------------------------------------------
  
  b <- data.frame(
    
    ref(x),
    
    measurement_concept_id =
      map("Lab_Test.csv", x$source_code),
    
    measurement_date =
      date(x$test_date),
    
    measurement_datetime =
      ifelse(
        is.na(x$test_time),
        NA_character_,
        paste(x$test_date, x$test_time)
      ),
    
    measurement_type_concept_id =
      constant(32856L, n),
    
    operator_concept_id =
      op,
    
    value_as_number =
      v,
    
    value_as_concept_id =
      answer,
    
    unit_concept_id =
      map(
        "Lab_units.csv",
        uc,
        optional = TRUE
      ),
    
    range_low =
      num(x$range_low),
    
    range_high =
      num(x$range_high),
    
    measurement_source_value =
      x$analyte,
    
    measurement_source_concept_id =
      constant(0L, n),
    
    unit_source_value =
      map(
        "Lab_units.csv",
        uc,
        field = "sourceName",
        optional = TRUE
      ),
    
    value_source_value =
      x$value
  )
  
  # ==========================================================
  # 3. COMBINE VITAL SIGNS AND LABORATORY RESULTS
  # ==========================================================
  
  y <- rbind(a, b)
  
  y$measurement_id <- ids(y)
  
  original_row_count <- nrow(y)
  
  # ==========================================================
  # 4. CONTROLLED SOURCE-VALUE ABBREVIATIONS
  #
  # OMOP CDM v5.4 permits a maximum of 50 characters
  # in measurement_source_value.
  #
  # Do not blindly truncate clinical descriptions.
  # ==========================================================
  
  measurement_rules <- c(
    "Oxygen saturation in Arterial blood by Pulse oximetry" =
      "Arterial oxygen saturation by pulse oximetry",
    "Hematocrit [Volume Fraction] of blood by automated count" =
      "Hematocrit [Vol fraction] blood, automated count",
    "Lymphocytes/100 leukocytes in blood by automated count" =
      "Lymphocytes/100 leukocytes, blood, automated count",
    "Mean corpuscular hemoglobin (MCH) by automated count" =
      "Mean corpuscular hemoglobin (MCH), automated",
    "Mean corpuscular hemoglobin concentration (MCHC) by automated count" =
      "Mean corpuscular Hb conc (MCHC), automated count",
    "Plateletcrit [Volume Fraction] in blood by automated count" =
      "Plateletcrit [Vol fraction] blood, automated count",
    "Platelet distribution width in blood by automated count" =
      "Platelet distribution width, blood, automated",
    "Erythrocytes [#/volume] in blood by automated count" =
      "Erythrocytes [#/volume], blood, automated count",
    "Erythrocyte distribution width [Ratio] by automated count" =
      "Erythrocyte distribution width [Ratio], automated",
    "Erythrocyte distribution width [Entitic volume] by automated count" =
      "Erythrocyte dist width [Entitic volume], automated",
    "Monocytes/100 leukocytes in blood by automated count" =
      "Monocytes/100 leukocytes, blood, automated count",
    "Neutrophils/100 leukocytes in blood by automated count" =
      "Neutrophils/100 leukocytes, blood, automated count",
    "Basophils/100 leukocytes in blood by automated count" =
      "Basophils/100 leukocytes, blood, automated count",
    "Eosinophils/100 leukocytes in blood by automated count" =
      "Eosinophils/100 leukocytes, blood, automated count",
    "Plasmodium sp identified in blood by light microscopy (thick smear)" =
      "Plasmodium sp, blood, thick smear light microscopy",
    "Granulocytes/100 leukocytes in blood by automated count" =
      "Granulocytes/100 leukocytes, blood, auto count",
    "Mid-size cells (monocytes, eosinophils, basophils) [#/volume] in blood" =
      "MID (mono/eos/baso) [#/volume] in blood",
    "Salmonella typhi IgM and IgG antibody in serum by rapid test" =
      "S. typhi IgM and IgG Ab, serum, rapid test",
    "HIV 1 and 2 antibody in serum or blood by rapid test" =
      "HIV 1 and 2 Ab, serum or blood, rapid test",
    "Coagulation panel (prothrombin time and activated partial thromboplastin time)" =
      "Coagulation panel (PT and aPTT)",
    "Erythrocyte sedimentation rate by Westergren method, 1 hour" =
      "ESR by Westergren method, 1 hour",
    "Erythrocyte sedimentation rate by Westergren method, 2 hours" =
      "ESR by Westergren method, 2 hours",
    "Activated partial thromboplastin time (aPTT) in platelet poor plasma" =
      "aPTT in platelet poor plasma",
    "Ova and parasites identified in stool by light microscopy" =
      "Ova and parasites, stool, light microscopy",
    "Treponema pallidum antibody in serum by hemagglutination (TPHA)" =
      "T. pallidum Ab, serum, hemagglutination (TPHA)",
    "SARS-CoV-2 antigen in respiratory specimen by rapid immunoassay" =
      "SARS-CoV-2 Ag, resp specimen, rapid immunoassay",
    "Hemoglobin.gastrointestinal in stool (occult blood)" =
      "Hemoglobin.gastrointestinal, stool (occult blood)",
    "Cryptosporidium / acid-fast organisms in stool by modified Ziehl-Neelsen stain" =
      "Cryptosporidium/AF organisms, stool, mod ZN stain",
    "Salmonella typhi O and H antibody in serum by Widal agglutination" =
      "S. typhi O and H Ab, serum, Widal agglutination",
    "Granulocytes [#/volume] in blood by automated count" =
      "Granulocytes [#/volume], blood, auto count"
  )
  
  # ==========================================================
  # 5. VALIDATE ABBREVIATION RULES
  # ==========================================================
  
  bad_rules <- which(nchar(unname(measurement_rules)) > 50L)
  if (length(bad_rules)) {
    print(data.frame(original = names(measurement_rules)[bad_rules],
                     abbreviation = unname(measurement_rules[bad_rules]),
                     length = nchar(measurement_rules[bad_rules])))
    stop("Measurement abbreviation exceeds 50 characters")
  }
  
  fail(
    !anyDuplicated(names(measurement_rules)),
    "Duplicate original measurement abbreviation rules"
  )
  
  fail(
    !anyDuplicated(unname(measurement_rules)),
    "Duplicate shortened measurement descriptions"
  )
  
  # ==========================================================
  # 6. APPLY CORRECTIONS
  # ==========================================================
  
  original <- as.character(
    y$measurement_source_value
  )
  
  corrected <- original
  
  original_length <- nchar(original)
  
  matched <- match(
    original,
    names(measurement_rules)
  )
  
  idx <- which(
    !is.na(original_length) &
      original_length > 50 &
      !is.na(matched)
  )
  
  corrected[idx] <- unname(
    measurement_rules[matched[idx]]
  )
  
  # ==========================================================
  # 7. CHECK FOR UNRESOLVED LENGTH VIOLATIONS
  # ==========================================================
  
  corrected_length <- nchar(corrected)
  
  remaining <- which(
    !is.na(corrected_length) &
      corrected_length > 50
  )
  
  audit_dir <- "ac_data/reports/source_value_corrections"
  
  dir.create(
    audit_dir,
    recursive = TRUE,
    showWarnings = FALSE
  )
  
  if (length(remaining) > 0L) {
    
    unresolved <- data.frame(
      
      measurement_id =
        y$measurement_id[remaining],
      
      original_value =
        original[remaining],
      
      actual_length =
        original_length[remaining],
      
      allowed_length =
        rep(50L, length(remaining)),
      
      stringsAsFactors = FALSE
    )
    
    write.csv(
      unresolved,
      file.path(
        audit_dir,
        "unresolved_measurement_values.csv"
      ),
      row.names = FALSE
    )
    
    print(
      sort(
        table(original[remaining]),
        decreasing = TRUE
      )
    )
    
    stop(
      "Unresolved measurement source-value violations: ",
      length(remaining),
      ". Review the unresolved measurement report."
    )
  }
  
  # ==========================================================
  # 8. CHECK FOR SOURCE-VALUE COLLISIONS
  #
  # Different original descriptions must not become
  # identical after abbreviation.
  # ==========================================================
  
  crosswalk <- unique(
    data.frame(
      original = original,
      corrected = corrected,
      stringsAsFactors = FALSE
    )
  )
  
  fail(
    !anyDuplicated(crosswalk$corrected),
    "Measurement abbreviation created a source-value collision"
  )
  
  # ==========================================================
  # 9. GENERATE CORRECTION AUDIT REPORT
  # ==========================================================
  
  correction_audit <- data.frame(
    
    measurement_id =
      y$measurement_id[idx],
    
    measurement_concept_id =
      y$measurement_concept_id[idx],
    
    original_value =
      original[idx],
    
    corrected_value =
      corrected[idx],
    
    original_length =
      original_length[idx],
    
    corrected_length =
      corrected_length[idx],
    
    stringsAsFactors = FALSE
  )
  
  write.csv(
    correction_audit,
    file.path(
      audit_dir,
      "measurement_corrections.csv"
    ),
    row.names = FALSE
  )
  
  # Save the complete abbreviation dictionary
  
  abbreviation_dictionary <- data.frame(
    
    original_value =
      names(measurement_rules),
    
    corrected_value =
      unname(measurement_rules),
    
    original_length =
      nchar(names(measurement_rules)),
    
    corrected_length =
      nchar(unname(measurement_rules)),
    
    stringsAsFactors = FALSE
  )
  
  write.csv(
    abbreviation_dictionary,
    file.path(
      audit_dir,
      "measurement_abbreviation_dictionary.csv"
    ),
    row.names = FALSE
  )
  
  # ==========================================================
  # 10. UPDATE FINAL MEASUREMENT TABLE
  # ==========================================================
  
  y$measurement_source_value <- corrected
  
  # ==========================================================
  # 11. FINAL VALIDATION
  # ==========================================================
  
  fail(
    nrow(y) == original_row_count,
    "Measurement record count changed during correction"
  )
  
  fail(
    all(
      is.na(y$measurement_source_value) |
        nchar(y$measurement_source_value) <= 50
    ),
    "Measurement source-value length validation failed"
  )
  
  fail(
    !anyDuplicated(y$measurement_id),
    "Duplicate measurement identifiers detected"
  )
  
  # ==========================================================
  # 12. REPORT TRANSFORMATION RESULTS
  # ==========================================================
  
  message(
    "Vital sign records: ",
    nrow(a)
  )
  
  message(
    "Laboratory records: ",
    nrow(b)
  )
  
  message(
    "Total measurement records: ",
    nrow(y)
  )
  
  message(
    "Measurement source values corrected: ",
    length(idx)
  )
  
  message(
    "Unique descriptions corrected: ",
    length(unique(original[idx]))
  )
  
  message(
    "Remaining measurement length violations: ",
    length(remaining)
  )
  
  message(
    "SUCCESS: Measurement transformation completed."
  )
  
  # Return the final OMOP measurement table
  
  result <- y
  
  result
})
