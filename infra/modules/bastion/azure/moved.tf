moved {
  from = azurerm_public_ip.this
  to   = azurerm_public_ip.bastion
}

moved {
  from = azurerm_network_interface.this
  to   = azurerm_network_interface.bastion
}

moved {
  from = azurerm_linux_virtual_machine.this
  to   = azurerm_linux_virtual_machine.bastion
}

moved {
  from = azurerm_route.this
  to   = azurerm_route.to_peer
}
