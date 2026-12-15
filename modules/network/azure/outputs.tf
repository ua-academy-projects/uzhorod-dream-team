output "network" {
  value = {
    id                  = azurerm_virtual_network.main.id
    name                = azurerm_virtual_network.main.name
    region              = var.region
    resource_group_name = azurerm_resource_group.uzhoroddreamteam_rg.name
    subnet_ids          = { for k, s in azurerm_subnet.subnet : k => s.id }
  }
}