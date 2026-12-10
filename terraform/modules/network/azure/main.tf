resource "azurerm_resource_group" "main" {
  name     = "${var.name}-rg"
  location = var.region
}

resource "azurerm_virtual_network" "main" {
  name                = "${var.name}-vnet"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = [var.cidr]
}

# VMs reach the internet through Azure default outbound access; no NAT gateway is
# created (like the existing managed NAT elsewhere, nothing extra to pay for).
resource "azurerm_subnet" "vms" {
  name                            = "vms"
  resource_group_name             = azurerm_resource_group.main.name
  virtual_network_name            = azurerm_virtual_network.main.name
  address_prefixes                = [var.vm_subnet]
  default_outbound_access_enabled = true
}
