output "principal_ids" {
  description = "System-assigned identity of each VM (bastion included), keyed by resource key."
  value       = { for key, vm in azurerm_linux_virtual_machine.vm : key => vm.identity[0].principal_id }
}
output "private_ips" {
  description = "Private address of each VM."
  value       = { for key, vm in azurerm_linux_virtual_machine.vm : key => vm.private_ip_address }
}
output "public_ips" {
  description = "Public address of each VM that has one."
  value       = { for key, ip in azurerm_public_ip.vm : key => ip.ip_address }
}
output "vm_ids" {
  description = "VM resource IDs."
  value       = { for key, vm in azurerm_linux_virtual_machine.vm : key => vm.id }
}
