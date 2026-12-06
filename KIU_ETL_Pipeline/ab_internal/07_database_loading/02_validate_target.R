# Missing nullable columns are allowed; missing mandatory fields are not.
issues <- list()
for(t in db_tables) {
  x <- db_data[[t]]; spec <- db_columns(t)
  db_assert(nrow(spec)>0,paste("Missing target table",t))
  db_assert(all(names(x)%in%spec$column_name),paste("Unknown columns in",t,paste(setdiff(names(x),spec$column_name),collapse=", ")))
  if(nrow(x)) {
    required <- spec$column_name[spec$is_nullable=="NO"]
    db_assert(all(required%in%names(x)),paste("Missing mandatory fields in",t,paste(setdiff(required,names(x)),collapse=", ")))
    for(k in required) db_assert(!anyNA(x[[k]]),paste("Missing required values",t,k))
  }
  for(k in intersect(names(x),spec$column_name)) {
    lim <- spec$character_maximum_length[match(k,spec$column_name)]
    if(!is.na(lim)) {
      bad <- which(nchar(x[[k]])>lim)
      if(length(bad)) issues[[length(issues)+1L]] <- data.frame(table=t,column=k,row=bad,length=nchar(x[[k]][bad]),limit=lim)
    }
  }
}
if(length(issues)) {
  write.csv(do.call(rbind,issues),file.path(db_report_dir,"field_length_issues.csv"),row.names=FALSE)
  stop("Field length violations: see field_length_issues.csv",call.=FALSE)
}
# Check every concept reference, including constants used by transformations.
used <- unique(unlist(lapply(db_data,function(x) unlist(x[grep("(^|_)concept_id$",names(x))],use.names=FALSE)),use.names=FALSE))
used <- unique(as.integer(used[!is.na(used)]))
db_assert(!anyNA(used),"Noninteger concept reference")
if(length(used)) {
  found <- DBI::dbGetQuery(kiu_con,paste0("SELECT concept_id FROM cdm.concept WHERE concept_id IN (",paste(used,collapse=","),")"))$concept_id
  db_assert(all(used%in%found),paste("Missing used concepts:",paste(setdiff(used,found),collapse=", ")))
}
