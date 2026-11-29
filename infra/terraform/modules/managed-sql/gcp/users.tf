locals {
  migration_password = var.cfg.managed_sql.secrets.migration_password
}

ephemeral "google_secret_manager_secret_version" "migration" {
  project = var.cfg.gcp.project_id
  secret  = var.secrets[local.migration_password].secret_id
  version = var.secrets[local.migration_password].version
}

resource "google_sql_user" "migration" {
  project             = var.cfg.gcp.project_id
  instance            = google_sql_database_instance.main.name
  name                = var.cfg.database.migration_user
  password_wo         = ephemeral.google_secret_manager_secret_version.migration.secret_data
  password_wo_version = lookup(var.revisions, local.migration_password, 1)
}
