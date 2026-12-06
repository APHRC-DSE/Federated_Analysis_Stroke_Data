local({
  admin <- db_connect('postgres')
  tryCatch({
    found <- DBI::dbGetQuery(admin,'SELECT datname FROM pg_database WHERE datname=$1',params=list(db_name))
    if(!nrow(found)) DBI::dbExecute(admin,paste('CREATE DATABASE',DBI::dbQuoteIdentifier(admin,db_name)))
  },finally=DBI::dbDisconnect(admin))
})
