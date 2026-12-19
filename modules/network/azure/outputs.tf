output "network" {
  value = {
    id                  = azurerm_virtual_network.main.id
    name                = azurerm_virtual_network.main.name
    region              = var.region
    resource_group_name = azurerm_resource_group.uzhoroddreamteam_rg.name
    resource_group_id   = azurerm_resource_group.uzhoroddreamteam_rg.id
    subnet_ids          = { for k, s in azurerm_subnet.subnet : k => s.id }
    private_cidr        = var.subnets["private"].cidr
    ingress             = one([for ip in azurerm_public_ip.ingress : { name = ip.name, address = ip.ip_address }])
  }
}
