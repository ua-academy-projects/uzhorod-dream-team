locals {
  name = var.config.prefix
  tags = { app = var.config.prefix, managed-by = "terraform" }
}

resource "azurerm_resource_group" "rg" {
  name     = local.name
  location = var.location
  tags     = local.tags

  lifecycle {
    precondition {
      condition     = var.subscription_id != ""
      error_message = "config.json puts something in Azure, but Azure is not set up: put AZURE_SUBSCRIPTION_ID in infra/bootstrap/bootstrap.env, run bootstrap.sh, source terraform.env."
    }
  }
}

resource "azurerm_virtual_network" "vnet" {
  name                = "${local.name}-vnet"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  address_space       = [var.network.vnet_cidr]
  tags                = local.tags
}

resource "azurerm_subnet" "public" {
  name                 = "public"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.network.public_subnet]
}

resource "azurerm_subnet" "private" {
  name                            = "private"
  resource_group_name             = azurerm_resource_group.rg.name
  virtual_network_name            = azurerm_virtual_network.vnet.name
  address_prefixes                = [var.network.subnet_cidr]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet" "database" {
  name                            = "database"
  resource_group_name             = azurerm_resource_group.rg.name
  virtual_network_name            = azurerm_virtual_network.vnet.name
  address_prefixes                = [var.network.database_subnet]
  default_outbound_access_enabled = false

  delegation {
    name = "postgres"

    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_route_table" "private" {
  name                = "${local.name}-private"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  tags                = local.tags
}

resource "azurerm_subnet_route_table_association" "private" {
  subnet_id      = azurerm_subnet.private.id
  route_table_id = azurerm_route_table.private.id
}
