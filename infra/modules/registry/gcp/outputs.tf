output "url" {
  description = "Docker registry path of the Artifact Registry repository."
  value       = "${var.config.region}-docker.pkg.dev/${var.config.project_id}/${var.config.registry.repository_id}"
}

output "repository" {
  description = "Location and name of the application Docker repository."
  value = {
    location = google_artifact_registry_repository.application.location
    name     = google_artifact_registry_repository.application.name
  }
}
