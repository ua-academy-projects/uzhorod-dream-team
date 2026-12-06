resource "google_artifact_registry_repository_iam_member" "reader" {
  project    = local.project_id
  location   = local.location
  repository = local.repo_id
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${var.image_puller.email}"
}
