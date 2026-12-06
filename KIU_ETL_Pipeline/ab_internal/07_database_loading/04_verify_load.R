db_summary <- data.frame(table=db_tables,expected=vapply(db_data,nrow,integer(1)),actual=vapply(db_tables,db_count,numeric(1)))
db_summary$passed <- db_summary$expected==db_summary$actual
write.csv(db_summary,file.path(db_report_dir,"database_load_summary.csv"),row.names=FALSE)
print(db_summary)
db_assert(all(db_summary$passed),"Database count reconciliation failed")
