locals {
  managed = try(var.config.kubernetes.managed, false)
  clouds  = distinct([for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud) if vm.kubernetes != null])
}

module "gcp" {
  source = "./gcp"
  count  = contains(local.clouds, "gcp") ? 1 : 0

  config  = var.config
  managed = local.managed
}

module "aws" {
  source = "./aws"
  count  = contains(local.clouds, "aws") ? 1 : 0

  config  = var.config
  managed = local.managed
}
