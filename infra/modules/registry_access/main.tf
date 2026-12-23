locals {
  prefix   = var.config.project.name_prefix
  project  = var.config.project.id
  azure    = toset([for k, s in var.vm_specs : k if s.cloud == "azure"])
  aws      = toset([for k, s in var.vm_specs : k if s.cloud == "aws"])
  external = length(local.azure) + length(local.aws) > 0
  uri      = one([for a in azuread_application.nodes : "api://${a.client_id}"])
  pool     = one(google_iam_workload_identity_pool.nodes[*].name)
  members = merge(
    { for k in local.azure : k => "principal://iam.googleapis.com/${local.pool}/subject/${var.identity[k].principal_id}" },
    { for k in local.aws : k => "principalSet://iam.googleapis.com/${local.pool}/attribute.aws_role/arn:aws:sts::${one(data.aws_caller_identity.current[*].account_id)}:assumed-role/${var.identity[k].id}" },
  )
}

resource "random_id" "pool" {
  count = local.external ? 1 : 0

  byte_length = 2
}

resource "google_iam_workload_identity_pool" "nodes" {
  count = local.external ? 1 : 0

  project                   = local.project
  workload_identity_pool_id = "${local.prefix}-nodes-${random_id.pool[0].hex}"
  display_name              = "${local.prefix} k3s nodes"
}

resource "azuread_application" "nodes" {
  count = length(local.azure) > 0 ? 1 : 0

  display_name = "${local.prefix}-iss-nodes"

  lifecycle {
    ignore_changes = [identifier_uris]
  }
}

resource "azuread_application_identifier_uri" "nodes" {
  count = length(local.azure) > 0 ? 1 : 0

  application_id = azuread_application.nodes[0].id
  identifier_uri = local.uri
}

resource "azuread_service_principal" "nodes" {
  count = length(local.azure) > 0 ? 1 : 0

  client_id = azuread_application.nodes[0].client_id
}

resource "google_iam_workload_identity_pool_provider" "azure" {
  count = length(local.azure) > 0 ? 1 : 0

  project                            = local.project
  workload_identity_pool_id          = google_iam_workload_identity_pool.nodes[0].workload_identity_pool_id
  workload_identity_pool_provider_id = "azure-nodes"
  attribute_mapping                  = { "google.subject" = "assertion.sub" }

  oidc {
    issuer_uri        = "https://sts.windows.net/${var.config.clouds.azure.tenant_id}/"
    allowed_audiences = [local.uri]
  }

  depends_on = [azuread_service_principal.nodes, azuread_application_identifier_uri.nodes]
}

data "aws_caller_identity" "current" {
  count = length(local.aws) > 0 ? 1 : 0
}

resource "google_iam_workload_identity_pool_provider" "aws" {
  count = length(local.aws) > 0 ? 1 : 0

  project                            = local.project
  workload_identity_pool_id          = google_iam_workload_identity_pool.nodes[0].workload_identity_pool_id
  workload_identity_pool_provider_id = "aws-nodes"
  attribute_mapping = {
    "google.subject"     = "assertion.arn"
    "attribute.aws_role" = "assertion.arn.contains('assumed-role') ? assertion.arn.extract('{account_arn}assumed-role/') + 'assumed-role/' + assertion.arn.extract('assumed-role/{role_name}/') : assertion.arn"
  }

  aws {
    account_id = data.aws_caller_identity.current[0].account_id
  }
}

resource "google_service_account_iam_member" "nodes" {
  for_each = setunion(local.azure, local.aws)

  service_account_id = "projects/${local.project}/serviceAccounts/${var.service_accounts[each.key]}"
  role               = "roles/iam.workloadIdentityUser"
  member             = local.members[each.key]
}
