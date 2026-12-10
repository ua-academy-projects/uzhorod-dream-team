locals {
  sku = { micro = "B_Standard_B1ms", small = "B_Standard_B2s", medium = "GP_Standard_D2ds_v5" }
}

# The server has its own small network in the database region (a trial
# subscription may get PostgreSQL only in some regions), peered with the VM
# network: access stays private across regions.
resource "azurerm_virtual_network" "database" {
  name                = "${var.name}-database-vnet"
  location            = var.region
  resource_group_name = var.resource_group_name
  address_space       = [var.cidr]
}

resource "azurerm_subnet" "database" {
  name                 = "database"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.database.name
  address_prefixes     = [var.cidr]
  # PostgreSQL adds this endpoint to its delegated subnet itself.
  service_endpoints = ["Microsoft.Storage"]
  delegation {
    name = "postgres"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_virtual_network_peering" "vms_to_database" {
  name                      = "vms-to-database"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = var.vnet_name
  remote_virtual_network_id = azurerm_virtual_network.database.id
}

resource "azurerm_virtual_network_peering" "database_to_vms" {
  name                      = "database-to-vms"
  resource_group_name       = var.resource_group_name
  virtual_network_name      = azurerm_virtual_network.database.name
  remote_virtual_network_id = var.vnet_id
}

resource "azurerm_private_dns_zone" "postgres" {
  name                = "${var.name}.private.postgres.database.azure.com"
  resource_group_name = var.resource_group_name
}

# The VMs resolve the server name through this zone; the database network needs it too.
resource "azurerm_private_dns_zone_virtual_network_link" "postgres" {
  for_each              = { vms = var.vnet_id, database = azurerm_virtual_network.database.id }
  name                  = "${var.name}-postgres-${each.key}"
  private_dns_zone_name = azurerm_private_dns_zone.postgres.name
  resource_group_name   = var.resource_group_name
  virtual_network_id    = each.value
}

resource "random_password" "admin" {
  length  = 32
  special = false
}

# Private access only: the server lives in the delegated subnet, no public endpoint.
resource "azurerm_postgresql_flexible_server" "main" {
  # The region is part of the name: Azure keeps a name bound to the region of a failed create.
  name                          = "${var.name}-pg-${var.region}-${var.suffix}"
  location                      = var.region
  resource_group_name           = var.resource_group_name
  version                       = var.postgres_version
  sku_name                      = local.sku[var.size]
  storage_mb                    = var.storage_gb * 1024
  delegated_subnet_id           = azurerm_subnet.database.id
  private_dns_zone_id           = azurerm_private_dns_zone.postgres.id
  public_network_access_enabled = false
  administrator_login           = "datamonitor"
  administrator_password        = random_password.admin.result
  backup_retention_days         = 7
  zone                          = var.zone
  depends_on                    = [azurerm_private_dns_zone_virtual_network_link.postgres, azurerm_virtual_network_peering.database_to_vms]
  lifecycle {
    # Without var.zone Azure picks one; moving a running server between zones needs a failover.
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "application" {
  name      = var.database_name
  server_id = azurerm_postgresql_flexible_server.main.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# The admin password goes to Key Vault for the application (it is also in the
# Terraform state, which is why the state bucket is private).
resource "azurerm_key_vault_secret" "admin_password" {
  name         = "${var.name}-database-admin-password"
  value        = random_password.admin.result
  key_vault_id = var.key_vault_id
  depends_on   = [var.key_vault_writer]
}
