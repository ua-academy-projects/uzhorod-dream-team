moved {
  from = azurerm_network_interface.this
  to   = azurerm_network_interface.vm
}

moved {
  from = azurerm_linux_virtual_machine.this
  to   = azurerm_linux_virtual_machine.vm
}
