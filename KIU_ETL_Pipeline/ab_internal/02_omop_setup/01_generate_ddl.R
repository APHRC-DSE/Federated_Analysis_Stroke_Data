# Generate official SQL in isolated, fresh directories.
writers <- c(ddl='writeDdl', pk='writePrimaryKeys', fk='writeForeignKeys', ix='writeIndex')
db_assert(all(writers %in% getNamespaceExports('CommonDataModel')), 'Unsupported CommonDataModel API')
generate_sql <- function(key) {
  folder <- tempfile(paste0(key, '_'), tmpdir=db_sql_dir)
  dir.create(folder, recursive=TRUE)
  getExportedValue('CommonDataModel', writers[[key]])(targetDialect='postgresql', cdmVersion='5.4', outputfolder=folder)
  f <- list.files(folder, pattern='\\.sql$', full.names=TRUE, recursive=TRUE)
  db_assert(length(f)==1L && file.info(f)$size>0, paste('SQL generation failed:',key))
  message('Generated: ', basename(f))
  f
}
db_ddl <- generate_sql('ddl')
db_pk <- generate_sql('pk')
db_fk <- generate_sql('fk')
db_ix <- generate_sql('ix')
db_sql_files <- c(db_ddl,db_pk,db_fk,db_ix)
