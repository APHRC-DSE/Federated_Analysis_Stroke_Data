if(!exists("kiu_con", inherits=FALSE) || !DBI::dbIsValid(kiu_con)) kiu_con <- db_connect(db_name)
db_assert(DBI::dbGetQuery(kiu_con,"SELECT current_database() AS db")$db == db_name, "Wrong database")
for(s in c("cdm","results","staging","audit")) DBI::dbExecute(kiu_con,paste("CREATE SCHEMA IF NOT EXISTS",DBI::dbQuoteIdentifier(kiu_con,s)))
message("Connected to ",db_name)
