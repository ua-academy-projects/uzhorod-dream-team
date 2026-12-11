locals {
  name     = "${var.config.prefix}-pg"
  database = var.config.database.managed
  tags     = { app = var.config.prefix, managed-by = "terraform" }
}

resource "azurerm_private_dns_zone" "pg" {
  name                = "${local.name}.private.postgres.database.azure.com"
  resource_group_name = var.resource_group
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "pg" {
  name                  = local.name
  resource_group_name   = var.resource_group
  private_dns_zone_name = azurerm_private_dns_zone.pg.name
  virtual_network_id    = var.network_id
  tags                  = local.tags
}

ephemeral "random_password" "admin" {
  length  = 32
  special = false
}

resource "azurerm_postgresql_flexible_server" "pg" {
  name                              = local.name
  resource_group_name               = var.resource_group
  location                          = var.location
  zone                              = var.zone
  version                           = local.database.version
  sku_name                          = var.size
  storage_mb                        = 32768
  auto_grow_enabled                 = true
  backup_retention_days             = 7
  delegated_subnet_id               = var.subnet_id
  private_dns_zone_id               = azurerm_private_dns_zone.pg.id
  public_network_access_enabled     = false
  administrator_login               = var.config.app.db_user
  administrator_password_wo         = ephemeral.random_password.admin.result
  administrator_password_wo_version = 1
  tags                              = local.tags

  depends_on = [azurerm_private_dns_zone_virtual_network_link.pg]
}

resource "azurerm_postgresql_flexible_server_database" "app" {
  name      = var.config.app.db_name
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}
