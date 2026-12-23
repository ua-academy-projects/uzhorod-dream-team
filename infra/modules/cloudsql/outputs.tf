output "connection_name" {
  value = google_sql_database_instance.postgres.connection_name
}

output "private_ip" {
  value = google_sql_database_instance.postgres.private_ip_address
}

output "database_name" {
  value = google_sql_database.app.name
}

output "iam_user_names" {
  value = { for k, u in google_sql_user.iam : k => u.name }
}
