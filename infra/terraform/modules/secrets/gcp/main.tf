resource "google_secret_manager_secret" "secret" {
  for_each = var.names

  project   = local.project_id
  secret_id = each.value
  replication {
    auto {}
  }
}
