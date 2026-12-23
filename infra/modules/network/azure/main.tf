resource "azurerm_resource_group" "stand" {
  name     = "${var.name_prefix}-rg"
  location = var.location

  tags = {
    iss-prefix = var.name_prefix
  }
}

resource "azurerm_virtual_network" "vnet" {
  name                = "${var.name_prefix}-vnet"
  resource_group_name = azurerm_resource_group.stand.name
  location            = azurerm_resource_group.stand.location
  address_space       = [var.vnet_cidr]
}

resource "azurerm_subnet" "nodes" {
  name                            = "${var.name_prefix}-subnet"
  resource_group_name             = azurerm_resource_group.stand.name
  virtual_network_name            = azurerm_virtual_network.vnet.name
  address_prefixes                = [var.subnet_cidr]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "nodes" {
  name                = "${var.name_prefix}-nsg"
  resource_group_name = azurerm_resource_group.stand.name
  location            = azurerm_resource_group.stand.location
}

resource "azurerm_subnet_network_security_group_association" "nodes" {
  subnet_id                 = azurerm_subnet.nodes.id
  network_security_group_id = azurerm_network_security_group.nodes.id
}

resource "azurerm_route_table" "nodes" {
  name                = "${var.name_prefix}-rt"
  resource_group_name = azurerm_resource_group.stand.name
  location            = azurerm_resource_group.stand.location
}

resource "azurerm_subnet_route_table_association" "nodes" {
  subnet_id      = azurerm_subnet.nodes.id
  route_table_id = azurerm_route_table.nodes.id
}

resource "azurerm_public_ip" "nat" {
  count = var.nat ? 1 : 0

  name                = "${var.name_prefix}-nat"
  resource_group_name = azurerm_resource_group.stand.name
  location            = azurerm_resource_group.stand.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = [var.zone]
}

resource "azurerm_nat_gateway" "nat" {
  count = var.nat ? 1 : 0

  name                = "${var.name_prefix}-nat"
  resource_group_name = azurerm_resource_group.stand.name
  location            = azurerm_resource_group.stand.location
  sku_name            = "Standard"
  zones               = [var.zone]
}

resource "azurerm_nat_gateway_public_ip_association" "nat" {
  count = var.nat ? 1 : 0

  nat_gateway_id       = azurerm_nat_gateway.nat[0].id
  public_ip_address_id = azurerm_public_ip.nat[0].id
}

resource "azurerm_subnet_nat_gateway_association" "nodes" {
  count = var.nat ? 1 : 0

  subnet_id      = azurerm_subnet.nodes.id
  nat_gateway_id = azurerm_nat_gateway.nat[0].id
}

resource "azurerm_subnet" "apiserver" {
  count = var.apiserver_subnet_cidr == null ? 0 : 1

  name                            = "${var.name_prefix}-apiserver"
  resource_group_name             = azurerm_resource_group.stand.name
  virtual_network_name            = azurerm_virtual_network.vnet.name
  address_prefixes                = [var.apiserver_subnet_cidr]
  default_outbound_access_enabled = false

  delegation {
    name = "aks-apiserver"
    service_delegation {
      name    = "Microsoft.ContainerService/managedClusters"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_subnet_route_table_association" "apiserver" {
  count = var.apiserver_subnet_cidr == null ? 0 : 1

  subnet_id      = azurerm_subnet.apiserver[0].id
  route_table_id = azurerm_route_table.nodes.id
}
