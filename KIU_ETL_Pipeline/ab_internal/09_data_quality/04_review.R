message("Review DQD JSON in ",quality_dir," and Achilles results in PostgreSQL results schema.")
write.csv(DBI::dbGetQuery(kiu_con,"SELECT table_name FROM information_schema.tables WHERE table_schema='results'"),file.path(quality_dir,"results_tables.csv"),row.names=FALSE)
issue_path <- file.path(quality_dir,"issue_register.csv")
if(!file.exists(issue_path)) write.csv(data.frame(check_id=character(),table=character(),description=character(),severity=character(),owner=character(),decision=character(),status=character()),issue_path,row.names=FALSE)
