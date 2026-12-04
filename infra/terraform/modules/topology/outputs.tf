output "active_clouds" {
  value       = local.active_clouds
  description = "Clouds in use: the default provider, the managed SQL provider and every VM's provider"
}

output "sql_provider" {
  value       = local.sql_provider
  description = "Cloud of the managed SQL instance: managed_sql.provider or the default provider. Null when managed SQL is off"
}

output "vm_names" {
  value       = local.vm_names
  description = "Names of the VMs deployed on each cloud. The db VM is left out when managed SQL serves Postgres"
}
