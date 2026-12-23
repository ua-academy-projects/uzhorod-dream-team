moved {
  from = google_sql_database_instance.this
  to   = google_sql_database_instance.postgres
}

moved {
  from = google_sql_database.this
  to   = google_sql_database.app
}
