locals {
  nodes         = try(var.config.kubernetes.managed, false) ? {} : { for name, vm in var.config.vms.instances : name => vm if vm.kubernetes != null }
  control_plane = sort([for name, vm in local.nodes : name if vm.kubernetes == "control_plane"])
  cloud         = length(local.nodes) > 0 ? coalesce(values(local.nodes)[0].cloud, var.config.default_cloud) : null
  clouds        = var.config.clouds
}

module "gcp" {
  source = "./gcp"
  count  = local.cloud == "gcp" ? 1 : 0

  config           = var.config
  region           = local.clouds.gcp.location.regions[var.config.region]
  zone             = local.clouds.gcp.location.zones[var.config.zone]
  subnet_cidr      = local.clouds.gcp.network.subnet_cidr
  network_id       = var.networks.gcp.network_id
  subnet_id        = var.networks.gcp.subnet_id
  api_nlb_ip_index = var.config.kubernetes.api_nlb_ip_index
  control_plane    = { for name in local.control_plane : name => var.instances[name].id }
}

module "aws" {
  source = "./aws"
  count  = local.cloud == "aws" ? 1 : 0

  config           = var.config
  subnet_cidr      = local.clouds.aws.network.subnet_cidr
  network_id       = var.networks.aws.network_id
  subnet_id        = var.networks.aws.subnet_id
  api_nlb_ip_index = var.config.kubernetes.api_nlb_ip_index
  control_plane    = { for name in local.control_plane : name => var.instances[name].id }
}

module "azure" {
  source = "./azure"
  count  = local.cloud == "azure" ? 1 : 0

  config           = var.config
  resource_group   = var.networks.azure.resource_group
  location         = var.networks.azure.location
  subnet_cidr      = local.clouds.azure.network.subnet_cidr
  subnet_id        = var.networks.azure.subnet_id
  api_nlb_ip_index = var.config.kubernetes.api_nlb_ip_index
  control_plane    = { for name in local.control_plane : name => var.instances[name].id }
}
