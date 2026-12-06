# Verify against the actual official DDL, not a version-dependent R metadata API.
cdm_structure <- function(schema) {
  DBI::dbGetQuery(kiu_con, paste(
    'SELECT table_name,column_name,ordinal_position,data_type,is_nullable,',
    'character_maximum_length,numeric_precision,numeric_scale,datetime_precision',
    'FROM information_schema.columns WHERE table_schema=$1',
    'ORDER BY table_name,ordinal_position'), params=list(schema))
}
expected_structure <- local({
  # Reference schema exists only inside a rolled-back transaction.
  reference_schema <- paste0('kiu_reference_', Sys.getpid())
  DBI::dbBegin(kiu_con)
  tryCatch({
    DBI::dbExecute(kiu_con, paste('CREATE SCHEMA', DBI::dbQuoteIdentifier(kiu_con,reference_schema)))
    db_exec_sql(db_ddl, schema=reference_schema)
    cdm_structure(reference_schema)
  }, finally=DBI::dbRollback(kiu_con))
})
db_assert(nrow(expected_structure)>0, 'Official reference DDL produced no columns')
actual_structure <- cdm_structure('cdm')
if (!nrow(actual_structure)) {
  DBI::dbWithTransaction(kiu_con, db_exec_sql(db_ddl))
  actual_structure <- cdm_structure('cdm')
}
write.csv(expected_structure,file.path(db_report_dir,'official_cdm_structure.csv'),row.names=FALSE)
write.csv(actual_structure,file.path(db_report_dir,'installed_cdm_structure.csv'),row.names=FALSE)
db_assert(identical(expected_structure,actual_structure), 'Installed CDM differs from official DDL; compare structure reports. No existing tables changed.')
message('SUCCESS: Official CDM structure verified.')
