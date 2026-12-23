locals {
  prefix     = var.config.project.name_prefix
  namespace  = "iss"
  workloads  = toset(concat(["history", "fetcher", "ui", "certbot", "cloudflared", "dbadmin"], var.registry_pull ? ["registry"] : []))
  k3s_issuer = "https://kubernetes.default.svc.cluster.local"
  issuer     = var.cluster_oidc ? var.issuer : local.k3s_issuer
  provider   = var.cluster_oidc ? google_iam_workload_identity_pool_provider.cluster[0] : google_iam_workload_identity_pool_provider.k3s
  condition  = "assertion.sub.startsWith('system:serviceaccount:${local.namespace}:')"
  subjects   = { for n in local.workloads : n => "system:serviceaccount:${local.namespace}:${n}" }
  project_roles = {
    history = ["roles/cloudsql.client", "roles/cloudsql.instanceUser"]
    fetcher = ["roles/cloudsql.client", "roles/cloudsql.instanceUser"]
    dbadmin = ["roles/cloudsql.client"]
  }
  secret_roles = {
    "cloudflared/roles/secretmanager.secretAccessor"   = { workload = "cloudflared", role = "roles/secretmanager.secretAccessor", secrets = ["CF_TUNNEL_TOKEN"] }
    "certbot/roles/secretmanager.secretAccessor"       = { workload = "certbot", role = "roles/secretmanager.secretAccessor", secrets = ["CLOUDFLARE_API_TOKEN", "LETSENCRYPT_STATE"] }
    "certbot/roles/secretmanager.secretVersionAdder"   = { workload = "certbot", role = "roles/secretmanager.secretVersionAdder", secrets = ["LETSENCRYPT_STATE"] }
    "certbot/roles/secretmanager.secretVersionManager" = { workload = "certbot", role = "roles/secretmanager.secretVersionManager", secrets = ["LETSENCRYPT_STATE"] }
    "ui/roles/secretmanager.secretAccessor"            = { workload = "ui", role = "roles/secretmanager.secretAccessor", secrets = ["LETSENCRYPT_STATE"] }
  }
  project_grants = merge([for n, roles in local.project_roles : { for r in roles : "${n}/${r}" => { workload = n, role = r } }]...)
  secret_conditions = {
    for k, g in local.secret_roles : k => join(" || ", [for s in g.secrets : "resource.name.startsWith(\"projects/${data.google_project.current.number}/secrets/${s}/\")"])
  }
}

data "google_project" "current" {
  project_id = var.config.project.id
}

resource "random_id" "pool" {
  byte_length = 2
}

resource "google_iam_workload_identity_pool" "cluster" {
  project                   = var.config.project.id
  workload_identity_pool_id = "${local.prefix}-k3s-${random_id.pool.hex}"
  display_name              = "${local.prefix} k3s"
}

resource "google_iam_workload_identity_pool_provider" "k3s" {
  project                            = var.config.project.id
  workload_identity_pool_id          = google_iam_workload_identity_pool.cluster.workload_identity_pool_id
  workload_identity_pool_provider_id = "k3s-oidc"
  disabled                           = var.cluster_oidc
  attribute_mapping                  = { "google.subject" = "assertion.sub" }
  attribute_condition                = local.condition

  oidc {
    issuer_uri = local.k3s_issuer
  }

  lifecycle {
    ignore_changes = [oidc[0].jwks_json]
  }
}

resource "random_id" "cluster" {
  count = var.cluster_oidc ? 1 : 0

  byte_length = 2
}

resource "google_iam_workload_identity_pool_provider" "cluster" {
  count = var.cluster_oidc ? 1 : 0

  project                            = var.config.project.id
  workload_identity_pool_id          = google_iam_workload_identity_pool.cluster.workload_identity_pool_id
  workload_identity_pool_provider_id = "cluster-oidc-${random_id.cluster[0].hex}"
  attribute_mapping                  = { "google.subject" = "assertion.sub" }
  attribute_condition                = local.condition

  oidc {
    issuer_uri = var.issuer
  }
}

resource "google_service_account" "workload" {
  for_each = local.workloads

  project      = var.config.project.id
  account_id   = "${local.prefix}-wl-${each.key}"
  display_name = "ISS k3s ${each.key}"
}

resource "google_service_account_iam_member" "workload_identity" {
  for_each = local.workloads

  service_account_id = google_service_account.workload[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.cluster.name}/subject/${local.subjects[each.key]}"
}

resource "google_project_iam_member" "project" {
  for_each = local.project_grants

  project = var.config.project.id
  role    = each.value.role
  member  = google_service_account.workload[each.value.workload].member
}

resource "google_project_iam_member" "secret" {
  for_each = local.secret_roles

  project = var.config.project.id
  role    = each.value.role
  member  = google_service_account.workload[each.value.workload].member

  condition {
    title      = "iss-wl-${each.value.workload}"
    expression = local.secret_conditions[each.key]
  }
}

resource "time_sleep" "iam" {
  create_duration = "30s"

  triggers = {
    grants = join(",", sort(concat(keys(local.project_grants), keys(local.secret_roles))))
  }

  depends_on = [google_service_account_iam_member.workload_identity, google_project_iam_member.project, google_project_iam_member.secret]
}
