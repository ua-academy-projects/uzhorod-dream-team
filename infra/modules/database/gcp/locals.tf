locals {
  enabled         = try(var.config.cloud_sql.managed, false)
  client_services = local.enabled && var.config.database.provider == "cloud_sql" ? var.client_services : toset([])
  config = var.config.cloud_sql == null ? null : merge(var.config.cloud_sql, {
    region = coalesce(try(var.config.cloud_sql.region, null), var.config.region)
    zone   = coalesce(try(var.config.cloud_sql.zone, null), var.config.zone)
  })
}
