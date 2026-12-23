output "vm" {
  value = {
    name        = azurerm_linux_virtual_machine.vm.name
    internal_ip = var.spec.ip
    self_link   = null
  }
}
