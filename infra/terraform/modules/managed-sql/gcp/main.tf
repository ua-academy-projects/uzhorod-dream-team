resource "google_sql_database_instance" "main" {
  project          = var.cfg.gcp.project_id
  name             = local.instance_name
  region           = local.region
  database_version = "POSTGRES_${var.cfg.managed_sql.version}"

  settings {
    edition                     = var.cfg.managed_sql.gcp.edition
    tier                        = local.mappings.sql_sizes[var.cfg.managed_sql.size]
    availability_type           = var.cfg.managed_sql.high_availability ? "REGIONAL" : "ZONAL"
    disk_type                   = local.mappings.sql_disk_types[var.cfg.managed_sql.disk_type]
    disk_size                   = var.cfg.managed_sql.disk_size_gb
    disk_autoresize             = true
    disk_autoresize_limit       = var.cfg.managed_sql.max_disk_size_gb
    deletion_protection_enabled = var.cfg.managed_sql.deletion_protection

    location_preference { zone = local.zone }

    backup_configuration {
      enabled                        = true
      start_time                     = var.cfg.managed_sql.backup_start_time
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = min(7, var.cfg.managed_sql.backup_retention_days)

      backup_retention_settings {
        retained_backups = var.cfg.managed_sql.backup_retention_days
        retention_unit   = "COUNT"
      }
    }

    ip_configuration {
      ipv4_enabled = false
      ssl_mode     = "ENCRYPTED_ONLY"

      psc_config {
        psc_enabled               = true
        allowed_consumer_projects = [var.cfg.gcp.project_id]
      }
    }
  }
}

resource "google_sql_database" "application" {
  project  = var.cfg.gcp.project_id
  instance = google_sql_database_instance.main.name
  name     = var.cfg.database.name
}
