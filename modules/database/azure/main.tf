# Azure Database for PostgreSQL Flexible Server, reached through a private endpoint with a static address in the private
# subnet. No delegated subnet and no private DNS zone: db-url holds the address, so a cluster in another cloud, which cannot
# resolve a private zone of Azure, connects the same way (as to Cloud SQL). TLS is required by the server (sslmode=require;
# verify-full would need the name of the server). settings.peering_cidr is GCP only.

locals {
  # storage_mb takes fixed sizes: the smallest one that holds disk_size_gb
  storage_sizes_mb = [32768, 65536, 131072, 262144, 524288, 1048576, 2097152, 4193280, 4194304, 8388608, 16777216, 33553408]
  storage_mb       = [for mb in local.storage_sizes_mb : mb if mb >= var.settings.disk_size_gb * 1024][0]

  database_url = "postgres://${var.settings.user}:${random_password.user.result}@${var.private_ip}:5432/${azurerm_postgresql_flexible_server_database.app.name}?sslmode=require"
}

# The name of a deleted server stays taken for a while, hence the suffix
resource "random_id" "suffix" {
  byte_length = 2
}

resource "random_password" "user" {
  length  = 24
  special = false
}

resource "azurerm_postgresql_flexible_server" "db" {
  name                = "${var.name}-db-${random_id.suffix.hex}"
  location            = var.region
  resource_group_name = var.resource_group_name

  version    = tostring(var.settings.version)
  sku_name   = var.settings.tier
  storage_mb = local.storage_mb
  zone       = var.settings.zone

  administrator_login    = var.settings.user
  administrator_password = random_password.user.result

  # only the private endpoint
  public_network_access_enabled = false

  # Azure keeps at least 7 days of backups; HA in another zone of the region
  backup_retention_days = 7

  dynamic "high_availability" {
    for_each = var.settings.ha ? [1] : []

    content {
      mode = "ZoneRedundant"
    }
  }

  # the standby zone is chosen by Azure; maintenance may move the primary
  lifecycle {
    ignore_changes = [zone, high_availability[0].standby_availability_zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "app" {
  name      = var.settings.database
  server_id = azurerm_postgresql_flexible_server.db.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# managed_db.deletion_protection: Azure refuses to delete the server while the lock is there (set it to false and apply first)
resource "azurerm_management_lock" "db" {
  count = var.settings.deletion_protection ? 1 : 0

  name       = "${var.name}-db"
  scope      = azurerm_postgresql_flexible_server.db.id
  lock_level = "CanNotDelete"
  notes      = "managed_db.deletion_protection in config.json"
}

resource "azurerm_private_endpoint" "db" {
  name                = "${var.name}-db"
  location            = var.region
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_id

  private_service_connection {
    name                           = "${var.name}-db"
    private_connection_resource_id = azurerm_postgresql_flexible_server.db.id
    subresource_names              = ["postgresqlServer"]
    is_manual_connection           = false
  }

  # the address of db-url, known at plan time
  ip_configuration {
    name               = "${var.name}-db"
    private_ip_address = var.private_ip
    subresource_name   = "postgresqlServer"
    member_name        = "postgresqlServer"
  }
}
