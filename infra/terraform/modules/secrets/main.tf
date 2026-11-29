locals {
  vms = {
    for name, vm in var.cfg.vm.instances : name => {
      provider = lookup(vm, "provider", var.cfg.provider)
      secrets  = toset(lookup(vm, "secrets", []))
    }
  }
  sql_secrets = var.cfg.modes.managed_sql ? values(var.cfg.managed_sql.secrets) : []
  vm_secrets = {
    for provider in ["gcp", "aws"] : provider => {
      for name, vm in local.vms : name => vm.secrets
      if vm.provider == provider && length(vm.secrets) > 0
    }
  }
  names = {
    for provider, vm_secrets in local.vm_secrets : provider => toset(concat(
      flatten([for secrets in values(vm_secrets) : tolist(secrets)]),
      provider == module.topology.sql_provider ? local.sql_secrets : [],
    ))
  }
}

module "gcp" {
  source = "./gcp"
  count  = length(local.names.gcp) > 0 ? 1 : 0

  cfg        = var.cfg
  names      = local.names.gcp
  vm_secrets = local.vm_secrets.gcp
  identities = var.identities.gcp
  payloads   = var.payloads
  revisions  = var.revisions
}

module "aws" {
  source = "./aws"
  count  = length(local.names.aws) > 0 ? 1 : 0

  cfg        = var.cfg
  names      = local.names.aws
  vm_secrets = local.vm_secrets.aws
  identities = var.identities.aws
  payloads   = var.payloads
  revisions  = var.revisions
}

module "topology" {
  source = "../topology"

  cfg = var.cfg
}
