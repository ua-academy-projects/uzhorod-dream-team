locals {
  prefix = var.config.project.name_prefix
  specs  = var.bastion_specs
}

module "gcp" {
  source = "./gcp"
  count  = can(local.specs.gcp) ? 1 : 0

  name_prefix     = local.prefix
  spec            = local.specs.gcp
  region          = var.locations.gcp.region
  zone            = var.locations.gcp.zone
  user_data       = var.user_data.gcp
  network_id      = var.network.gcp.network_id
  network_name    = var.network.gcp.network_name
  subnetwork_id   = var.network.gcp.subnetwork_id
  routed_cidrs    = var.routed_cidrs.gcp
  psa             = var.psa
  psa_peering     = var.psa ? var.network.gcp.psa_peering : null
  service_account = var.service_account
}

module "azure" {
  source = "./azure"
  count  = can(local.specs.azure) ? 1 : 0

  name_prefix         = local.prefix
  spec                = local.specs.azure
  zone                = var.locations.azure.zone
  user_data           = try(var.user_data.azure, "")
  resource_group_name = var.network.azure.resource_group_name
  location            = var.network.azure.location
  subnet_id           = var.network.azure.subnet_id
  route_table_name    = var.network.azure.route_table_name
  routed_cidrs        = var.routed_cidrs.azure
  identity            = var.identity.azure
  admin_user          = var.admin_user
  ssh_public_key      = var.ssh_public_key
}

module "aws" {
  source = "./aws"
  count  = can(local.specs.aws) ? 1 : 0

  name_prefix        = local.prefix
  spec               = local.specs.aws
  region             = var.locations.aws.region
  user_data          = try(var.user_data.aws, "")
  subnet_id          = var.network.aws.public_subnet_id
  route_table_id     = var.network.aws.private_route_table_id
  routed_cidrs       = var.routed_cidrs.aws
  security_group_ids = var.security_group_ids
  parameter          = try(var.config.tailscale.aws_parameter, "/iss/tailscale-auth-key")
}
