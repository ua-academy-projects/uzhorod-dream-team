output "network_id" {
  description = "The VNet"
  value       = azurerm_virtual_network.vnet.id
}

output "subnet_id" {
  description = "The private subnet of the VMs"
  value       = azurerm_subnet.private.id
}

output "public_subnet_id" {
  description = "The bastion's subnet"
  value       = azurerm_subnet.public.id
}

output "database_subnet_id" {
  description = "The subnet delegated to PostgreSQL"
  value       = azurerm_subnet.database.id
}

output "route_table" {
  description = "The private subnet's route table: the bastion adds 0.0.0.0/0 -> itself there (NAT)"
  value       = azurerm_route_table.private.name
}

output "resource_group" {
  description = "Everything of the project in Azure lives in this resource group"
  value       = azurerm_resource_group.rg.name
}

output "location" {
  value = azurerm_resource_group.rg.location
}
