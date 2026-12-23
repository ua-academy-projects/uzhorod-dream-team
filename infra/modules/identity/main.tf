locals {
  keys = { for c in ["azure", "aws"] : c => toset([for k, s in var.vm_specs : k if s.cloud == c]) }
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds_used, "azure") ? 1 : 0

  name_prefix         = var.config.project.name_prefix
  resource_group_name = var.network.azure.resource_group_name
  location            = var.network.azure.location
  keys                = setunion(local.keys.azure, can(var.bastion_specs.azure) ? ["azure-jump"] : [])
  vault               = can(var.bastion_specs.azure)
}

module "aws" {
  source = "./aws"
  count  = length(local.keys.aws) > 0 ? 1 : 0

  name_prefix = var.config.project.name_prefix
  keys        = local.keys.aws
}
