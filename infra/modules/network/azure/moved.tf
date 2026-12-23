moved {
  from = azurerm_resource_group.this
  to   = azurerm_resource_group.stand
}

moved {
  from = azurerm_virtual_network.this
  to   = azurerm_virtual_network.vnet
}

moved {
  from = azurerm_subnet.this
  to   = azurerm_subnet.nodes
}

moved {
  from = azurerm_network_security_group.this
  to   = azurerm_network_security_group.nodes
}

moved {
  from = azurerm_subnet_network_security_group_association.this
  to   = azurerm_subnet_network_security_group_association.nodes
}

moved {
  from = azurerm_route_table.this
  to   = azurerm_route_table.nodes
}

moved {
  from = azurerm_subnet_route_table_association.this
  to   = azurerm_subnet_route_table_association.nodes
}

moved {
  from = azurerm_nat_gateway.this
  to   = azurerm_nat_gateway.nat
}

moved {
  from = azurerm_nat_gateway_public_ip_association.this
  to   = azurerm_nat_gateway_public_ip_association.nat
}

moved {
  from = azurerm_subnet_nat_gateway_association.this
  to   = azurerm_subnet_nat_gateway_association.nodes
}
