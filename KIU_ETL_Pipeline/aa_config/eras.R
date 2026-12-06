# ============================================================
# KIU STROKE OMOP CDM ETL
# File: aa_config/eras.R
# Purpose: Construct drug and condition eras
# ============================================================

era <- function(x, prefix, start, end, count, gaps = FALSE) {
  
  # 1. Identify the concept field and exclude unmapped concepts
  cfield <- paste0(prefix, "_concept_id")
  x <- x[x[[cfield]] != 0, ]
  
  # 2. Sort records by patient, concept and event dates
  x <- x[order(
    x$person_id, x[[cfield]], x[[start]], x[[end]]
  ), ]
  
  result <- list()
  j <- 0L
  
  # 3. Process individual clinical events
  for (i in seq_len(nrow(x))) {
    
    a <- x[i, ]
    s <- a[[start]]
    e <- a[[end]]
    
    # Use the start date when the end date is missing
    if (is.na(e)) e <- s
    
    # Start a new era when the patient or concept changes,
    # or when the gap exceeds 30 days
    if (
      j == 0L ||
      a$person_id != result[[j]]$person_id ||
      a[[cfield]] != result[[j]][[cfield]] ||
      as.numeric(s - result[[j]]$end) > 30
    ) {
      
      j <- j + 1L
      
      result[[j]] <- list(
        person_id = a$person_id,
        concept = a[[cfield]],
        start = s,
        end = e,
        count = 1L,
        gap = 0L
      )
      
      names(result[[j]])[2] <- cfield
      
    } else {
      
      # Extend the existing era and update event counts
      z <- result[[j]]
      z$gap <- z$gap + max(0, as.numeric(s - z$end) - 1)
      z$end <- max(z$end, e)
      z$count <- z$count + 1L
      
      result[[j]] <- z
    }
  }
  
  # 4. Combine eras or return an empty table
  y <- if (length(result)) {
    do.call(rbind, lapply(result, as.data.frame))
  } else {
    setNames(
      data.frame(
        integer(), integer(),
        as.Date(character()), as.Date(character()),
        integer(), integer()
      ),
      c("person_id", cfield, "start", "end", "count", "gap")
    )
  }
  
  # 5. Assign OMOP-specific column names
  names(y)[3:6] <- c(
    paste0(prefix, "_era_start_date"),
    paste0(prefix, "_era_end_date"),
    count,
    "gap_days"
  )
  
  # Retain gap days only when required
  if (!gaps) y$gap_days <- NULL
  
  # 6. Generate unique era identifiers
  y[[paste0(prefix, "_era_id")]] <- ids(y)
  
  y
}