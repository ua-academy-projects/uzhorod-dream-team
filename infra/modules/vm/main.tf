locals {
  prefix = var.config.project.name_prefix
  by     = { for c in ["gcp", "azure", "aws"] : c => { for k, s in var.vm_specs : k => s if s.cloud == c } }
}

module "gcp" {
  source   = "./gcp"
  for_each = local.by.gcp

  name_prefix     = local.prefix
  key             = each.key
  spec            = each.value
  zone            = var.locations.gcp.zone
  subnetwork_id   = var.network.gcp.subnetwork_id
  user_data       = var.user_data[each.key]
  service_account = lookup(var.service_accounts, each.key, null)
}

module "azure" {
  source   = "./azure"
  for_each = local.by.azure

  name_prefix         = local.prefix
  key                 = each.key
  spec                = each.value
  zone                = var.locations.azure.zone
  resource_group_name = var.network.azure.resource_group_name
  location            = var.network.azure.location
  subnet_id           = var.network.azure.subnet_id
  user_data           = var.user_data[each.key]
  identity            = var.identity[each.key]
  admin_user          = var.admin_user
  ssh_public_key      = var.ssh_public_key
}

module "aws" {
  source   = "./aws"
  for_each = local.by.aws

  name_prefix        = local.prefix
  key                = each.key
  spec               = each.value
  subnet_id          = var.network.aws.private_subnet_id
  user_data          = var.user_data[each.key]
  instance_profile   = var.identity[each.key].id
  security_group_ids = var.security_group_ids[each.value.role]
}
