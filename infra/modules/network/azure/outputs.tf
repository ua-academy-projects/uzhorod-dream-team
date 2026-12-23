output "resource_group_name" {
  value = azurerm_resource_group.stand.name
}

output "location" {
  value = azurerm_resource_group.stand.location
}

output "zone" {
  value = var.zone
}

output "vnet_id" {
  value = azurerm_virtual_network.vnet.id
}

output "subnet_id" {
  value      = azurerm_subnet.nodes.id
  depends_on = [azurerm_subnet_network_security_group_association.nodes, azurerm_subnet_route_table_association.nodes]
}

output "nsg_name" {
  value = azurerm_network_security_group.nodes.name
}

output "route_table_name" {
  value = azurerm_route_table.nodes.name
}

output "nat" {
  value = length(azurerm_nat_gateway.nat) > 0
}

output "subnet_cidr" {
  value = one(azurerm_subnet.nodes.address_prefixes)
}

output "nat_gateway_id" {
  value = one(azurerm_nat_gateway.nat[*].id)
}

output "apiserver_subnet_id" {
  value = one(azurerm_subnet.apiserver[*].id)
}

output "apiserver_subnet_cidr" {
  value = one([for s in azurerm_subnet.apiserver : s.address_prefixes[0]])
}

output "apiserver_delegation" {
  value = one([for s in azurerm_subnet.apiserver : s.delegation[0].service_delegation[0].name])
}

output "apiserver_route_table_associated" {
  value = length(azurerm_subnet_route_table_association.apiserver) == 1
}
