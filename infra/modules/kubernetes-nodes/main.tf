# K3s has no GKE Workload Identity, so pods use the node's metadata identity.
# Keep this account narrow: only what the application pods need.
resource "google_service_account" "node" {
  project      = var.project_id
  account_id   = var.account_id
  display_name = "Data Monitor K3s node"
}

locals {
  # Cloud-neutral permission words (config.json) to project roles; read_images is
  # granted on the repository below.
  project_roles = {
    connect_database = "roles/cloudsql.client"
    write_logs       = "roles/logging.logWriter"
    write_metrics    = "roles/monitoring.metricWriter"
  }
}

resource "google_project_iam_member" "node" {
  for_each = toset([for word in var.permissions : local.project_roles[word] if contains(keys(local.project_roles), word)])
  project  = var.project_id
  role     = each.value
  member   = "serviceAccount:${google_service_account.node.email}"
}

resource "google_artifact_registry_repository_iam_member" "node_reader" {
  count      = contains(var.permissions, "read_images") ? 1 : 0
  project    = var.project_id
  location   = var.repository.location
  repository = var.repository.name
  role       = "roles/artifactregistry.reader"
  member     = "serviceAccount:${google_service_account.node.email}"
}

resource "google_secret_manager_secret_iam_member" "node_secrets" {
  for_each  = var.secret_ids
  project   = var.project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.node.email}"
}

# The K3s join token. Terraform owns the secret, not its value: the k3s Ansible
# role adds the first version (the running cluster's token, or a new random one)
# so the token never sits in the Terraform state. Nodes get no access to it.
resource "google_secret_manager_secret" "cluster_token" {
  project   = var.project_id
  secret_id = var.token_secret_id

  replication {
    auto {}
  }
}
