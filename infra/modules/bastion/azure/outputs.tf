output "bastion" {
  value = {
    name        = azurerm_linux_virtual_machine.bastion.name
    internal_ip = var.spec.ip
    external_ip = azurerm_public_ip.bastion.ip_address
  }
}


output "routes" {
  value = [for r in azurerm_route.to_peer : { dest = r.address_prefix, next_hop = r.next_hop_in_ip_address }]
}
