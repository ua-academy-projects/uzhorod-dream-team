locals {
  repo_id    = google_artifact_registry_repository.main_repo.repository_id
  project_id = var.cfg.gcp.project_id
  location   = var.cfg.gcp.region
}

resource "google_artifact_registry_repository" "main_repo" {
  project       = local.project_id
  location      = local.location
  repository_id = var.cfg.registry.name
  description   = var.cfg.registry.description
  format        = "DOCKER"
}
