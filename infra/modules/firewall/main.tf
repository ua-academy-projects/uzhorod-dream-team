locals {
  clouds = keys(var.networks)

  peers = { for cloud in local.clouds : cloud => [for other in local.clouds : var.config.clouds[other].network.subnet_cidr if other != cloud] }

  internal_ports = distinct(concat(var.config.network.internal_ports, var.config.database.type == "vm" ? ["5432"] : []))

  managed    = try(var.config.kubernetes.managed, false)
  k8s_clouds = distinct([for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud) if vm.kubernetes != null])
  k3s_clouds = local.managed ? [] : local.k8s_clouds
}

module "gcp" {
  source = "./gcp"
  count  = contains(local.clouds, "gcp") ? 1 : 0

  config            = var.config
  network_id        = var.networks.gcp.network_id
  subnet_cidr       = var.config.clouds.gcp.network.subnet_cidr
  peer_cidrs        = local.peers.gcp
  internal_ports    = local.internal_ports
  ssh_allowed_cidrs = var.ssh_allowed_cidrs
  k3s               = contains(local.k3s_clouds, "gcp")
  pods_cidrs        = local.managed && contains(local.k8s_clouds, "gcp") ? [var.config.clouds.gcp.network.pods_cidr] : []
}

module "aws" {
  source = "./aws"
  count  = contains(local.clouds, "aws") ? 1 : 0

  config            = var.config
  network_id        = var.networks.aws.network_id
  subnet_cidr       = var.config.clouds.aws.network.subnet_cidr
  peer_cidrs        = local.peers.aws
  internal_ports    = local.internal_ports
  ssh_allowed_cidrs = var.ssh_allowed_cidrs
  k3s               = contains(local.k3s_clouds, "aws")
}

module "azure" {
  source = "./azure"
  count  = contains(local.clouds, "azure") ? 1 : 0

  config            = var.config
  network           = var.config.clouds.azure.network
  subnets           = { public = var.networks.azure.public_subnet_id, private = var.networks.azure.subnet_id }
  resource_group    = var.networks.azure.resource_group
  location          = var.networks.azure.location
  peer_cidrs        = local.peers.azure
  internal_ports    = local.internal_ports
  ssh_allowed_cidrs = var.ssh_allowed_cidrs
  k3s               = contains(local.k3s_clouds, "azure")
  aks_pods_cidr     = local.managed && contains(local.k8s_clouds, "azure") ? var.config.clouds.azure.network.pods_cidr : null
}
