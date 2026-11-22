locals {
  vm_providers = [for vm in values(var.cfg.vm.instances) : coalesce(try(vm.provider, null), var.cfg.provider)]
  gcp_in_use   = contains(concat([var.cfg.provider], local.vm_providers), "gcp")
}

module "gcp" {
  source = "./gcp"
  count  = local.gcp_in_use ? 1 : 0

  cfg         = var.cfg
  alert_email = var.alert_email
  identities  = var.identities.gcp
}
