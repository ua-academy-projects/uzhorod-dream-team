output "connection_name" {
  description = "Cloud SQL connection name (project:region:instance) for the connector, or null."
  value       = try(google_sql_database_instance.main[0].connection_name, null)
}
output "private_ip" {
  description = "Cloud SQL private IP address, or null."
  value       = try(google_sql_database_instance.main[0].private_ip_address, null)
}
