locals {
  cloudsql_keys  = toset([for k, v in var.config.vms : k if v.service_account && var.config.app.POSTGRES_BACKEND == "cloudsql" && contains(var.vm_keys, k)])
  agent_keys     = var.config.monitoring.ops_agent ? var.vm_keys : toset([])
  app_keys       = toset([for k in var.vm_keys : k if var.config.vms[k].role != "bastion"])
  keys           = setunion(local.cloudsql_keys, local.agent_keys, local.app_keys)
  cloudsql_roles = ["roles/cloudsql.client", "roles/cloudsql.instanceUser"]
  agent_roles    = ["roles/logging.logWriter", "roles/monitoring.metricWriter"]
  grants = merge(
    { for pair in setproduct(local.cloudsql_keys, local.cloudsql_roles) : "${pair[0]}/${pair[1]}" => { key = pair[0], role = pair[1] } },
    { for pair in setproduct(local.agent_keys, local.agent_roles) : "${pair[0]}/${pair[1]}" => { key = pair[0], role = pair[1] } },
  )
}

data "google_client_openid_userinfo" "me" {}

resource "google_service_account" "app" {
  for_each = local.keys

  project      = var.config.project.id
  account_id   = "${var.config.project.name_prefix}-${each.key}"
  display_name = "ISS ${each.key}"
}

resource "google_project_iam_member" "grant" {
  for_each = local.grants

  project = var.config.project.id
  role    = each.value.role
  member  = google_service_account.app[each.value.key].member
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
    emails = join(",", sort([for a in google_service_account.app : a.email]))
  }

  depends_on = [google_project_iam_member.grant, google_service_account_iam_member.terraform_user]
}
