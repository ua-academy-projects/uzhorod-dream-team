output "active_clouds" {
  value       = local.active_clouds
  description = "Clouds in use: the default provider plus every VM's provider"
}

output "vms" {
  value       = local.vms
  description = "VMs by cloud and name, with vm.defaults and vm.defaults.<cloud> applied"
}

output "bastions" {
  value       = local.bastions
  description = "Bastion settings by cloud, with vm.defaults and vm.defaults.<cloud> applied"
}
