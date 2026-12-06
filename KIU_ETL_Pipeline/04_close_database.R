if(exists("kiu_con") && DBI::dbIsValid(kiu_con)) DBI::dbDisconnect(kiu_con)
for(k in c("kiu_con","kiu_password","quality_connection")) if(exists(k,inherits=FALSE)) rm(list=k)
message("Database session closed.")
