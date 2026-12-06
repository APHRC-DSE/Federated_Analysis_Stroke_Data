# Defines checks; called inside the installation transaction before commit.
validate_vocabularies <- function() {
  keys <- c(concept='concept_id',vocabulary='vocabulary_id',domain='domain_id',concept_class='concept_class_id',relationship='relationship_id')
  for(t in names(keys)) {
    k <- keys[[t]]
    bad <- DBI::dbGetQuery(kiu_con,sprintf('SELECT EXISTS (SELECT 1 FROM cdm.%s GROUP BY %s HAVING count(*)>1 OR %s IS NULL) AS bad',t,k,k))$bad[[1]]
    db_assert(!bad,paste('Invalid vocabulary key:',t,k))
  }
  refs <- list(concept=c(vocabulary_id='vocabulary.vocabulary_id',domain_id='domain.domain_id',concept_class_id='concept_class.concept_class_id'), vocabulary=c(vocabulary_concept_id='concept.concept_id'), domain=c(domain_concept_id='concept.concept_id'), concept_class=c(concept_class_concept_id='concept.concept_id'), relationship=c(relationship_concept_id='concept.concept_id',reverse_relationship_id='relationship.relationship_id'), concept_relationship=c(concept_id_1='concept.concept_id',concept_id_2='concept.concept_id',relationship_id='relationship.relationship_id'), concept_ancestor=c(ancestor_concept_id='concept.concept_id',descendant_concept_id='concept.concept_id'), concept_synonym=c(concept_id='concept.concept_id',language_concept_id='concept.concept_id'), drug_strength=c(drug_concept_id='concept.concept_id',ingredient_concept_id='concept.concept_id',amount_unit_concept_id='concept.concept_id',numerator_unit_concept_id='concept.concept_id',denominator_unit_concept_id='concept.concept_id'))
  report <- list()
  for(t in names(refs)) for(k in names(refs[[t]])) {
    target <- strsplit(refs[[t]][[k]],'.',fixed=TRUE)[[1]]
    sql <- sprintf('SELECT count(*) AS n, min(a.%s)::text AS example FROM cdm.%s a WHERE a.%s IS NOT NULL AND NOT EXISTS (SELECT 1 FROM cdm.%s b WHERE b.%s=a.%s)',k,t,k,target[1],target[2],k)
    x <- DBI::dbGetQuery(kiu_con,sql)
    report[[length(report)+1L]] <- data.frame(table=t,column=k,target=refs[[t]][[k]],orphans=as.numeric(x$n),example=x$example)
    message('Checked ',t,'.',k,': ',x$n,' orphan rows')
  }
  report <- do.call(rbind,report)
  write.csv(report,file.path(db_report_dir,'vocabulary_integrity.csv'),row.names=FALSE)
  db_assert(all(report$orphans==0),'Vocabulary integrity failed; see vocabulary_integrity.csv')
}
