# No automatic replacement. Existing records require explicit manual review.
existing_counts <- vapply(db_tables,db_count,numeric(1))
db_assert(all(existing_counts==0),"Clinical tables already populated. No rows changed; use a fresh development database or review existing load.")
DBI::dbWithTransaction(kiu_con,{
  for(t in db_tables) {
    x <- db_data[[t]]
    if(nrow(x)) DBI::dbAppendTable(kiu_con,db_ident(t),x)
    db_assert(db_count(t)==nrow(x),paste("Load count mismatch",t))
  }
  db_exec_sql(db_pk)
  # Official DDL may omit keys needed by foreign keys. Only add required single-column vocabulary keys.
  keys <- c(concept='concept_id',vocabulary='vocabulary_id',domain='domain_id',concept_class='concept_class_id',relationship='relationship_id')
  for(t in names(keys)) {
    k <- keys[[t]]
    exists <- DBI::dbGetQuery(kiu_con,"SELECT EXISTS (SELECT 1 FROM information_schema.table_constraints tc JOIN information_schema.key_column_usage ku ON tc.constraint_schema=ku.constraint_schema AND tc.constraint_name=ku.constraint_name AND tc.table_name=ku.table_name WHERE tc.table_schema='cdm' AND tc.table_name=$1 AND tc.constraint_type IN ('PRIMARY KEY','UNIQUE') GROUP BY tc.constraint_name HAVING count(*)=1 AND min(ku.column_name)=$2) AS ok",params=list(t,k))$ok[[1]]
    if(!exists) DBI::dbExecute(kiu_con,sprintf('ALTER TABLE cdm.%s ADD CONSTRAINT kiu_unique_%s UNIQUE (%s)',t,t,k))
  }
  db_exec_sql(db_fk)
  db_exec_sql(db_ix)
})
