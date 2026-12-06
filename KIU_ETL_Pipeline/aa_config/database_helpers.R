db_assert <- function(ok, msg) if(!isTRUE(ok)) stop(msg, call.=FALSE)
db_ident <- function(t) DBI::Id(schema="cdm", table=t)
db_count <- function(t) as.numeric(DBI::dbGetQuery(kiu_con, paste0("SELECT count(*) AS n FROM ", DBI::dbQuoteIdentifier(kiu_con, db_ident(t))))$n)
db_connect <- function(database) DBI::dbConnect(RPostgres::Postgres(), host=db_host, port=db_port, user=db_user, password=kiu_password, dbname=database)
db_columns <- function(t) DBI::dbGetQuery(kiu_con, "SELECT column_name,data_type,is_nullable,character_maximum_length FROM information_schema.columns WHERE table_schema='cdm' AND table_name=$1 ORDER BY ordinal_position", params=list(t))
db_exec_sql <- function(path, schema="cdm") {
  sql <- paste(readLines(path, warn=FALSE), collapse="\n")
  sql <- SqlRender::render(sql, cdmDatabaseSchema=schema)
  for(stmt in SqlRender::splitSql(sql)) if(nzchar(trimws(stmt))) DBI::dbExecute(kiu_con, stmt)
}
db_read_csv <- function(path) read.csv(path, colClasses="character", check.names=FALSE, na.strings="", fileEncoding="UTF-8-BOM")
db_tables <- c("location","care_site","person","visit_occurrence","observation_period","condition_occurrence","drug_exposure","procedure_occurrence","measurement","observation","death","drug_era","condition_era","dose_era","cdm_source")
db_vocab_tables <- c("concept","vocabulary","domain","concept_class","relationship","concept_relationship","concept_synonym","concept_ancestor","drug_strength")
# Fail explicitly on unsupported package arguments before running an analysis.
db_api_call <- function(package, name, args) {
  fn <- getExportedValue(package,name)
  unsupported <- setdiff(names(args),names(formals(fn)))
  db_assert(!length(unsupported),paste(package,name,'unsupported arguments:',paste(unsupported,collapse=', ')))
  do.call(fn,args)
}
