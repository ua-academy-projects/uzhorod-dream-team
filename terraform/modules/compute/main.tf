module "gcp" {
  count                  = var.gcp_config == null ? 0 : 1
  source                 = "./gcp"
  config                 = var.gcp_config
  subnet_id              = var.gcp_subnet_id
  service_account_emails = var.gcp_service_accounts
  router_enabled         = var.gcp_router_enabled
  router_secret_id       = try(var.gcp_config.compute.bastion.auth_secret_id, null)
  network_cidr           = try(var.gcp_config.network.subnet.cidr, null)
}

module "aws" {
  count              = length(var.aws_instances) > 0 ? 1 : 0
  source             = "./aws"
  name               = var.aws_config.name
  region             = var.aws_config.region
  instances          = var.aws_instances
  images             = var.aws_images
  subnet_ids         = var.aws_subnet_ids
  security_group_ids = var.aws_security_group_ids
  profiles           = var.aws_profiles
  bastion            = var.aws_config.compute.bastion
  router_enabled     = var.aws_router_enabled
  peer_cidr          = var.gcp_peer_cidr
  intercloud_ports   = var.aws_intercloud_ports
  bastion_sg_id      = var.aws_bastion_security_group_id
  network_cidrs      = [for subnet in values(var.aws_config.network.private_subnets) : subnet.cidr]
}

module "azure" {
  source                         = "./azure"
  count                          = var.azure == null ? 0 : 1
  location                       = var.azure.location
  resource_group_name            = var.azure.resource_group_name
  subnet_id                      = var.azure.subnet_id
  application_security_group_ids = var.azure.application_security_group_ids
  instances                      = var.azure.instances
  bastion                        = var.azure.bastion
  images                         = var.azure.images
  admin_user                     = var.azure.admin_user
  ssh_public_key                 = var.azure.ssh_public_key
}
