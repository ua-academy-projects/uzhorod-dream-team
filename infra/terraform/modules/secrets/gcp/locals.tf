locals {
  project_id = var.cfg.gcp.project_id
  secret_members = flatten([
    for vm_name, secrets in var.vm_secrets : [
      for secret_name in secrets : {
        key         = "${vm_name}/${secret_name}"
        secret_name = secret_name
        email       = var.service_accounts[vm_name].email
      }
    ]
  ])
}
