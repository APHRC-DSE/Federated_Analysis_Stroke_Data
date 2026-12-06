# KIU Stroke OMOP CDM 5.4 — revised development project

Based on the six latest uploaded script archives/files. Earlier synthetic inputs, templates and mapping files are bundled for a clean development run; they are not the user's latest local data. Athena files, local processed outputs, CPT logs and package-specific readme were not supplied. Preserve those locally. Do not overwrite corrected processed files or local mapping decisions with the bundled examples.

## Install and resume
1. Back up your existing project and database. Extract to a separate directory. Copy the existing local `ac_data/vocabulary` (all files including CPT utilities), `ac_data/processed` (corrected clinical outputs), and your current `ac_data/mappings` into it. Open the RStudio project.
2. Run `source("check_project.R")` to parse scripts locally. For a clean synthetic run only, run `source("01_main.R")`; otherwise skip this to preserve corrected outputs.
3. Run `Sys.setenv(KIU_REPLACE_VOCABULARY="YES")` then `source("02_main_database.R")`. Existing clinical data prevents replacement. The vocabulary installation transaction rolls back on integrity failure. CPT preprocessing operates on a cached copy, not original files.
4. CPT: default Windows path opens the supplied batch launcher in a visible console, allowing official authentication. Follow package instructions. For unattended operation, configure a licensed, authorized noninteractive launcher via `KIU_CPT_COMMAND`, `KIU_CPT_ARGS`, and `KIU_CPT_INTERACTIVE=NO`; do not put passwords in arguments. Exact supported authentication depends on the supplied Athena utility. If it fails, inspect the console or logs and the package readme. No fabricated CPT records or disabled constraints. Cache is accepted only if file hashes match and processing verifies CPT presence and preservation of original concept IDs.
5. After database success, `Sys.unsetenv("KIU_REPLACE_VOCABULARY")`; `source("03_main_quality.R")`; `source("04_close_database.R")` when done.

## Review notes
- Retained latest care-site and visit corrections; care-site concept is provisional and discharge outcome is not a documented destination.
- Location correction is restricted to the known synthetic DRC/Uganda anomaly and audited; real source requires custodian approval. Shared location key handles missing district.
- All 30 measurement abbreviations checked statically for uniqueness and length. Other overlength target values are reported together; no automatic blanket truncation. Existing drug truncation is audited and blocked in production.
- Vocabulary checks are defined before installation, executed inside transaction, and clinical FK installation uses explicit required single-column vocabulary uniqueness constraints. No extra composite keys invented.
- Actual vocabulary version is used for CDM_SOURCE if the installed None vocabulary row provides it.
- This remains a development pipeline: real-data production approval, lab units, concept constants, era semantics (including ingredient-level drug eras), source clinical semantics and quality package compatibility require review. R and PostgreSQL are unavailable in the build environment; no end-to-end execution or CPT authentication test was performed. The package-specific CPT launcher was not provided, so its exact invocation cannot be guaranteed. A visible console is a fallback, not a guarantee of unattended operation.
