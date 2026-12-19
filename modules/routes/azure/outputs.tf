# Not simply the id of the subnet: whoever takes it waits until the subnet has its way out (and the route to a remote database)
output "private_subnet_id" {
  value = azurerm_subnet_nat_gateway_association.subnet["private"].subnet_id

  depends_on = [
    azurerm_nat_gateway_public_ip_association.nat,
    azurerm_route.forward,
    azurerm_subnet_route_table_association.forward,
  ]
}
