resource "google_artifact_registry_repository_iam_member" "reader" {
  for_each = var.vm_images

  project    = local.project_id
  location   = local.location
  repository = local.repo_id
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${var.identities[each.key].email}"
}
