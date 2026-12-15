output "connection" {
  value = {
    host     = google_sql_database_instance.db.private_ip_address
    port     = 5432
    database = google_sql_database.app.name
    user     = google_sql_user.app.name
  }
}

output "password" {
  value     = random_password.user.result
  sensitive = true
}

output "database_url" {
  value     = local.database_url
  sensitive = true
}
output "instance_name" {
  value = google_sql_database_instance.db.name
}
