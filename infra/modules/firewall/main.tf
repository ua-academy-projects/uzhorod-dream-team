locals {
  prefix = var.config.project.name_prefix
  common = {
    name_prefix = local.prefix
    admin_cidrs = var.config.access.admin_cidrs
    ssh_port    = try(var.config.access.ssh_port, 22)
    udp_port    = try(var.config.tailscale.udp_port, 41641)
  }
  k8s_cloud = try(var.kubernetes.cloud, "")
}

module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds_used, "gcp") ? 1 : 0

  common      = local.common
  network_id  = var.network.gcp.network_id
  bastion     = try(var.bastion_specs.gcp, null)
  subnet_cidr = var.subnets.gcp
  peer_cidrs  = var.peer_node_cidrs.gcp
  psa_cidr    = var.psa_cidr
  managed     = var.kubernetes.type == "managed"
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds_used, "azure") ? 1 : 0

  common              = local.common
  resource_group_name = var.network.azure.resource_group_name
  nsg_name            = var.network.azure.nsg_name
  bastion             = try(var.bastion_specs.azure, null)
  subnet_cidr         = var.subnets.azure
  peer_cidrs          = var.peer_node_cidrs.azure
  managed             = var.kubernetes.type == "managed"
  pod_cidr            = local.k8s_cloud == "azure" ? var.kubernetes.pod_cidr : null
  apiserver_cidr      = local.k8s_cloud == "azure" ? try(var.config.clouds.azure.apiserver_subnet_cidr, null) : null
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds_used, "aws") ? 1 : 0

  common      = local.common
  vpc_id      = var.network.aws.vpc_id
  bastion     = try(var.bastion_specs.aws, null)
  subnet_cidr = var.subnets.aws
  peer_cidrs  = var.peer_node_cidrs.aws
  managed     = var.kubernetes.type == "managed"
  pod_cidr    = local.k8s_cloud == "aws" ? var.kubernetes.pod_cidr : null
}
