locals {
  prefix      = var.config.project.name_prefix
  keys        = setunion(var.node_keys, var.gcp_bastion ? ["gcp-jump"] : [])
  agent_keys  = var.config.monitoring.ops_agent ? local.keys : toset([])
  agent_roles = ["roles/logging.logWriter", "roles/monitoring.metricWriter"]
  grants      = { for pair in setproduct(local.agent_keys, local.agent_roles) : "${pair[0]}/${pair[1]}" => { key = pair[0], role = pair[1] } }
  secret      = try(var.config.tailscale.gcp_secret, "TAILSCALE_AUTH_KEY")
}

data "google_client_openid_userinfo" "me" {}

data "google_project" "current" {
  project_id = var.config.project.id
}

resource "google_service_account" "app" {
  for_each = local.keys

  project      = var.config.project.id
  account_id   = "${local.prefix}-${each.key}"
  display_name = "ISS ${each.key}"
}

resource "google_project_iam_member" "grant" {
  for_each = local.grants

  project = var.config.project.id
  role    = each.value.role
  member  = google_service_account.app[each.value.key].member
}

resource "google_project_iam_member" "tailscale" {
  count = var.gcp_bastion ? 1 : 0

  project = var.config.project.id
  role    = "roles/secretmanager.secretAccessor"
  member  = google_service_account.app["gcp-jump"].member

  condition {
    title      = "iss-secrets-gcp-jump"
    expression = "resource.name.startsWith(\"projects/${data.google_project.current.number}/secrets/${local.secret}/\")"
  }
}

resource "google_service_account_iam_member" "terraform_user" {
  for_each = local.keys

  service_account_id = google_service_account.app[each.key].name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${data.google_client_openid_userinfo.me.email}"
}

resource "time_sleep" "iam" {
  create_duration = "30s"

  triggers = {
    emails = join(",", sort(concat([for a in google_service_account.app : a.email], google_service_account.gke_nodes[*].email)))
  }

  depends_on = [google_project_iam_member.grant, google_project_iam_member.tailscale, google_service_account_iam_member.terraform_user, google_project_iam_member.gke_nodes, google_service_account_iam_member.gke_nodes_user]
}

resource "google_service_account" "gke_nodes" {
  count = var.gke_nodes ? 1 : 0

  project      = var.config.project.id
  account_id   = "${local.prefix}-gke-nodes"
  display_name = "ISS GKE nodes"
}

resource "google_project_iam_member" "gke_nodes" {
  count = var.gke_nodes ? 1 : 0

  project = var.config.project.id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = google_service_account.gke_nodes[0].member
}

resource "google_service_account_iam_member" "gke_nodes_user" {
  count = var.gke_nodes ? 1 : 0

  service_account_id = google_service_account.gke_nodes[0].name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${data.google_client_openid_userinfo.me.email}"
}
