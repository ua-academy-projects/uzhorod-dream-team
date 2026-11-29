resource "google_secret_manager_secret" "tailscale_auth_key" {
  project   = var.cfg.gcp.project_id
  secret_id = var.cfg.tailscale.auth_key_secret

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "tailscale_auth_key" {
  secret      = google_secret_manager_secret.tailscale_auth_key.id
  secret_data = var.tailscale_auth_key

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_secret_manager_secret_iam_member" "tailscale_auth_key" {
  project   = var.cfg.gcp.project_id
  secret_id = google_secret_manager_secret.tailscale_auth_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.bastion.email}"
}
