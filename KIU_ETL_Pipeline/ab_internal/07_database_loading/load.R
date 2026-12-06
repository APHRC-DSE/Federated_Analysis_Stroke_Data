# KIU OMOP ETL — load

# Run after main.R, against a dedicated empty candidate schema with official CDM DDL.
load_candidate <- function(con,schema) {
  stopifnot(grepl("^cdm_candidate_[a-z0-9_]+$",schema))
  DBI::dbWithTransaction(con,{
    for(n in names(out)) {
      t <- DBI::Id(schema=schema,table=n)
      q <- DBI::dbQuoteIdentifier(con,t)
      stopifnot(DBI::dbGetQuery(con,paste("SELECT count(*) AS n FROM",q))$n==0)
      DBI::dbAppendTable(con,t,out[[n]])
      stopifnot(as.numeric(DBI::dbGetQuery(con,paste("SELECT count(*) AS n FROM",q))$n)==nrow(out[[n]]))
    }
  })
}
