dqd_file <- normalizePath(
  "ac_data/reports/data_quality/kiu_dqd.json",
  winslash = "/",
  mustWork = TRUE
)

print(dqd_file)

DataQualityDashboard::viewDqDashboard(
  jsonPath = dqd_file,
  launch.browser = TRUE
)