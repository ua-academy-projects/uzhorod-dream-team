locals {
  providers = {
    azure = try("//iam.googleapis.com/${google_iam_workload_identity_pool_provider.azure[0].name}", null)
    aws   = try("//iam.googleapis.com/${google_iam_workload_identity_pool_provider.aws[0].name}", null)
    gcp   = null
  }
  auth = {
    for k, s in var.vm_specs : k => {
      cloud           = s.cloud
      audience        = s.cloud == "azure" ? local.uri : null
      client_id       = s.cloud == "azure" ? var.identity[k].client_id : null
      provider        = local.providers[s.cloud]
      service_account = s.cloud == "gcp" ? null : var.service_accounts[k]
    }
  }
}

output "registry_auth" {
  value = { for k, a in local.auth : k => jsonencode({ for n, v in a : n => v if v != null }) }
}

output "pool" {
  value = local.pool
}

output "members" {
  value = local.members
}
