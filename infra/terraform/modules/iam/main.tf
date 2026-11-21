locals {
  providers = toset([for vm in values(var.cfg.vm.instances) : lookup(vm, "provider", var.cfg.provider)])
}

module "gcp" {
  source = "./gcp"
  count  = contains(local.providers, "gcp") ? 1 : 0

  cfg = var.cfg
}

module "aws" {
  source = "./aws"
  count  = contains(local.providers, "aws") ? 1 : 0

  cfg = var.cfg
}
