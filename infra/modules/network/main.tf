locals {
  clouds    = var.config.clouds
  k8s_cloud = try(var.kubernetes.cloud, "")
  gcp_addresses = merge(
    { for k, s in var.vm_specs : k => s.ip if s.cloud == "gcp" },
    can(var.bastion_specs.gcp) ? { "gcp-jump" = var.bastion_specs.gcp.ip } : {},
  )
}

module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds_used, "gcp") ? 1 : 0

  name_prefix = var.config.project.name_prefix
  region      = var.locations.gcp.region
  subnet_cidr = local.clouds.gcp.subnet_cidr
  psa_cidr    = local.clouds.gcp.psa_cidr
  psa         = var.config.app.POSTGRES_BACKEND == "cloudsql"
  addresses   = local.gcp_addresses
  secondary_ranges = local.k8s_cloud == "gcp" ? {
    "${var.config.project.name_prefix}-pods"     = var.kubernetes.pod_cidr
    "${var.config.project.name_prefix}-services" = var.kubernetes.service_cidr
  } : {}
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds_used, "azure") ? 1 : 0

  name_prefix = var.config.project.name_prefix
  location    = var.locations.azure.region
  zone        = var.locations.azure.zone
  vnet_cidr   = local.clouds.azure.vnet_cidr
  subnet_cidr = local.clouds.azure.subnet_cidr
  nat         = contains(var.nat_clouds, "azure")

  apiserver_subnet_cidr = local.k8s_cloud == "azure" ? local.clouds.azure.apiserver_subnet_cidr : null
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds_used, "aws") ? 1 : 0

  name_prefix        = var.config.project.name_prefix
  zone               = var.locations.aws.zone
  vpc_cidr           = local.clouds.aws.vpc_cidr
  subnet_cidr        = local.clouds.aws.subnet_cidr
  public_subnet_cidr = local.clouds.aws.public_subnet_cidr
  nat                = contains(var.nat_clouds, "aws")
  pod_cidr           = local.k8s_cloud == "aws" ? var.kubernetes.pod_cidr : null
  node_subnets       = local.k8s_cloud == "aws" ? var.kubernetes.node_subnets : {}
}
