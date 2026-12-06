db_packages <- c("DBI", "RPostgres", "rstudioapi", "CommonDataModel", "SqlRender", "DatabaseConnector", "data.table")
missing_db <- db_packages[!vapply(db_packages, requireNamespace, logical(1), quietly=TRUE)]
if(length(missing_db)) install.packages(missing_db, repos="https://cloud.r-project.org")
stopifnot(all(vapply(db_packages, requireNamespace, logical(1), quietly=TRUE)))
