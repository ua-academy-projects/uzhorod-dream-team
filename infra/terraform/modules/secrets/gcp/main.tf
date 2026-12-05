resource "google_secret_manager_secret" "secret" {
  for_each = var.names

  project   = var.cfg.gcp.project_id
  secret_id = each.value
  replication {
    auto {}
  }
}
