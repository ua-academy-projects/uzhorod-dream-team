locals {
  service_secrets = distinct(flatten([for service in values(var.cfg.services) : try(service.secrets, [])]))
  sql_secrets     = var.cfg.modes.managed_sql ? values(var.cfg.managed_sql.secrets) : []
  names = {
    for provider in ["gcp", "aws"] : provider => toset(concat(
      provider == var.cfg.provider ? local.service_secrets : [],
      provider == var.topology.sql_provider ? local.sql_secrets : [],
    ))
  }
}

module "gcp" {
  source = "./gcp"
  count  = length(local.names.gcp) > 0 ? 1 : 0

  cfg        = var.cfg
  names      = local.names.gcp
  payloads   = var.payloads
  revisions  = var.revisions
  principals = var.principals
}

module "aws" {
  source = "./aws"
  count  = length(local.names.aws) > 0 ? 1 : 0

  cfg       = var.cfg
  names     = local.names.aws
  payloads  = var.payloads
  revisions = var.revisions
}
