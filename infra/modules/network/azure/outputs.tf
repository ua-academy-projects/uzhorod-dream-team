output "resource_group_name" {
  description = "Resource group that holds every Azure resource of the deployment."
  value       = azurerm_resource_group.main.name
}
output "location" {
  description = "Azure region of the resource group."
  value       = azurerm_resource_group.main.location
}
output "vnet_name" {
  description = "Virtual network name."
  value       = azurerm_virtual_network.main.name
}
output "vnet_id" {
  description = "Virtual network ID."
  value       = azurerm_virtual_network.main.id
}
output "vm_subnet_id" {
  description = "VM subnet ID."
  value       = azurerm_subnet.vms.id
}
output "aks_subnet_id" {
  description = "AKS node subnet ID, or null."
  value       = try(azurerm_subnet.aks[0].id, null)
}
