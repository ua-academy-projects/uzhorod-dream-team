output "active_clouds" {
  value       = local.active_clouds
  description = "Clouds in use: the default provider, the managed SQL provider and every VM's provider"
}

output "sql_provider" {
  value       = local.sql_provider
  description = "Cloud of the managed SQL instance: managed_sql.provider or the default provider. Null when managed SQL is off"
}

output "vms" {
  value       = local.vms
  description = "VMs by cloud and name, with vm.defaults and vm.defaults.<cloud> applied"
}

output "bastions" {
  value       = local.bastions
  description = "Bastion settings by cloud, with vm.defaults and vm.defaults.<cloud> applied"
}
