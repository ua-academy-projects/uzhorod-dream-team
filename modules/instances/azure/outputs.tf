output "instances" {
  value = {
    for name, vm in azurerm_linux_virtual_machine.vm : name => {
      role       = local.instances[name].role
      zone       = local.instances[name].zone
      self_link  = vm.id
      private_ip = azurerm_network_interface.vm[name].private_ip_address
      public_ip  = try(azurerm_public_ip.vm[name].ip_address, "")
      nic_id     = azurerm_network_interface.vm[name].id # the load balancers attach NICs
    }
  }
}
