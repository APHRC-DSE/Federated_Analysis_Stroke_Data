# Password retained only in this R session; never written to disk.
if(!exists("kiu_password", inherits=FALSE)) {
  kiu_password <- Sys.getenv("KIU_DB_PASSWORD")
  if(!nzchar(kiu_password)) {
    db_assert(rstudioapi::isAvailable(), "Set KIU_DB_PASSWORD securely or run in RStudio.")
    kiu_password <- rstudioapi::askForPassword(paste("PostgreSQL password for", db_user))
  }
  db_assert(length(kiu_password)==1L && !is.na(kiu_password) && nzchar(kiu_password), "Login cancelled")
}
