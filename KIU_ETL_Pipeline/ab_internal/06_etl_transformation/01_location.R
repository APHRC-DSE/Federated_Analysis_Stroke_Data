# ============================================================
# KIU STROKE OMOP CDM v5.4 ETL
# Transformation 01: LOCATION
# ============================================================
#
# Purpose:
# Create a geographical reference table containing one record
# per distinct combination of district and country.
#
# Source table:
#   patients.csv
#
# Source variables:
#   district
#   country
#
# Target table:
#   OMOP CDM LOCATION
#
# Mapping reference:
#   KIU Stroke ETL Mapping, Final - 25 November 2026
#   LOCATION table, pages 23-24.
#
# Dependencies:
#   CARE_SITE and PERSON use location_id from this table.
#
# ============================================================


# ------------------------------------------------------------
# 1. Define a unique geographical lookup key
# ------------------------------------------------------------
#
# Combine district and country to distinguish locations.
#
# District alone is insufficient because different countries
# may have districts with identical names.
#
# Missing districts are represented by an empty string when
# constructing the lookup key. The original district value
# remains unchanged in the LOCATION table.
#
# Example:
#   Bushenyi | Uganda
#
# This function is also available to subsequent transformations.

location_key <- function(district, country) {
  
  paste(
    ifelse(is.na(district), "", district),
    country,
    sep = " | "
  )
  
}


# ============================================================
# 2. TRANSFORMATION: SOURCE DATA TO OMOP LOCATION
# ============================================================

out[["location"]] <- local({
  
  
  # ----------------------------------------------------------
  # 2.1 Extract relevant source variables
  # ----------------------------------------------------------
  #
  # Only district and country are required to construct
  # geographical locations from the patient source table.
  
  patient_locations <- src$patients[
    c("district", "country")
  ]
  
  
  # ----------------------------------------------------------
  # 2.2 Define the healthcare facility location
  # ----------------------------------------------------------
  #
  # Kampala International University Teaching Hospital
  # (KIUTH) is located in Bushenyi, Uganda.
  #
  # Include this location explicitly to ensure that the
  # subsequent CARE_SITE transformation can reference it,
  # even if no patient resides in Bushenyi.
  
  facility_location <- data.frame(
    district = "Bushenyi",
    country = "Uganda"
  )
  
  
  # ----------------------------------------------------------
  # 2.3 Combine patient and healthcare facility locations
  # ----------------------------------------------------------
  #
  # Append the facility location to the patient locations.
  #
  # Remove duplicate district-country combinations so that
  # each geographical location appears only once.
  
  x <- unique(
    rbind(
      patient_locations,
      facility_location
    )
  )
  
  
  # ----------------------------------------------------------
  # 2.4 Validate country information
  # ----------------------------------------------------------
  #
  # Country is required by this project-specific
  # geographical lookup strategy.
  #
  # Stop the transformation if any country is missing.
  # Missing countries must be investigated at source.
  
  fail(
    !anyNA(x$country),
    "Missing country; review source"
  )
  
  
  # ----------------------------------------------------------
  # 2.5 Sort geographical locations
  # ----------------------------------------------------------
  #
  # Sort by district and country before generating identifiers.
  #
  # This ensures consistent identifier assignment when the
  # same source locations are processed again.
  #
  # Locations with missing districts are placed last.
  
  x <- x[
    order(
      x$district,
      x$country,
      na.last = TRUE
    ),
    ,
    drop = FALSE
  ]
  
  
  # ----------------------------------------------------------
  # 2.6 Validate district character length
  # ----------------------------------------------------------
  #
  # OMOP CDM v5.4 defines county as VARCHAR(20).
  #
  # The source district is mapped directly to county.
  #
  # Stop if any district exceeds the permitted length.
  # Do not silently truncate geographical information.
  # Any correction must be reviewed and approved.
  
  fail(
    !any(
      nchar(x$district) > 20,
      na.rm = TRUE
    ),
    paste(
      "District exceeds 20 characters;",
      "approve source correction"
    )
  )
  
  
  # ----------------------------------------------------------
  # 2.7 Construct the OMOP LOCATION table
  # ----------------------------------------------------------
  #
  # Apply the approved source-to-target mapping rules.
  #
  # Optional fields unavailable in the source are omitted.
  # These remain NULL when loaded into the official OMOP
  # database structure.
  
  data.frame(
    
    # --------------------------------------------------------
    # LOCATION_ID
    # --------------------------------------------------------
    # Generate a sequential unique identifier for each
    # distinct district-country combination.
    #
    # This identifier becomes the primary key of LOCATION
    # and is referenced by PERSON and CARE_SITE.
    
    location_id = ids(x),
    
    
    # --------------------------------------------------------
    # COUNTY
    # --------------------------------------------------------
    # Copy the source district directly.
    #
    # Ugandan districts represent the second administrative
    # level and are mapped to the OMOP county field.
    
    county = x$district,
    
    
    # --------------------------------------------------------
    # LOCATION_SOURCE_VALUE
    # --------------------------------------------------------
    # Preserve the district-country combination using the
    # geographical lookup key defined above.
    #
    # Example: Bushenyi | Uganda
    #
    # The same key is used by downstream transformations
    # to retrieve the corresponding location_id.
    
    location_source_value = location_key(
      x$district,
      x$country
    ),
    
    
    # --------------------------------------------------------
    # COUNTRY_SOURCE_VALUE
    # --------------------------------------------------------
    # Preserve the original country value from the source.
    
    country_source_value = x$country,
    
    
    # --------------------------------------------------------
    # COUNTRY_CONCEPT_ID
    # --------------------------------------------------------
    # Retrieve the standardized OMOP concept identifier
    # using the existing concept() lookup function.
    #
    # Apply the lookup separately to each country.
    #
    # vapply() ensures that each lookup returns one integer
    # concept identifier.
    #
    # The existing lookup configuration determines the
    # concept identifier assigned to each country.
    
    country_concept_id = vapply(
      x$country,
      concept,
      integer(1)
    )
    
  )
  
})
