db_data <- setNames(lapply(db_tables,function(t) db_read_csv(file.path(db_output_dir,paste0(t,".csv")))),db_tables)
db_assert(nrow(db_data$person)==295L,"Expected 295 synthetic patients")
db_assert(nrow(db_data$visit_occurrence)==295L,"Expected 295 synthetic visits")

version <- DBI::dbGetQuery(kiu_con,"SELECT vocabulary_version FROM cdm.vocabulary WHERE vocabulary_id='None'")$vocabulary_version
if(length(version)==1L && !is.na(version) && nzchar(version)) db_data$cdm_source$vocabulary_version <- version
