resource "google_secret_manager_secret_iam_member" "tailscale_auth_key" {
  project   = var.cfg.gcp.project_id
  secret_id = var.cfg.tailscale.auth_key_secret
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.bastion.email}"
}
