output "identity" {
  description = "The managed identity the VM runs as"
  value       = azurerm_user_assigned_identity.vm.principal_id
}

output "id" {
  description = "The VM's network interface, for the layers built on it (the load balancer takes network interfaces)"
  value       = azurerm_network_interface.vm.id
}

output "internal_ip" {
  value = local.internal_ip
}

output "external_ip" {
  value = var.vm.bastion ? azurerm_public_ip.bastion[0].ip_address : null
}

output "vm_id" {
  value = azurerm_linux_virtual_machine.vm.id
}

output "identity_id" {
  value = azurerm_user_assigned_identity.vm.id
}
