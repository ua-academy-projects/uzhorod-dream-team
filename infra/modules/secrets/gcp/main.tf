locals {
  labels = { app = var.config.prefix, managed-by = "terraform" }
}

resource "google_secret_manager_secret" "secret" {
  for_each  = toset(var.secrets)
  secret_id = "${var.config.prefix}-${each.key}"
  labels    = local.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "db_password" {
  count                  = contains(var.secrets, "db-password") ? 1 : 0
  secret                 = google_secret_manager_secret.secret["db-password"].id
  secret_data_wo         = var.db_password
  secret_data_wo_version = var.db_password_version
}
