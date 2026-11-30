locals {
  clouds = keys(var.networks)

  peers = { for cloud in local.clouds : cloud => [for other in local.clouds : var.config.clouds[other].network.subnet_cidr if other != cloud] }

  internal_ports = distinct(concat(var.config.network.internal_ports, var.config.database.type == "vm" ? ["5432"] : []))

  k3s_cloud = length(try(var.config.k3s.nodes, {})) > 0 ? coalesce(var.config.k3s.cloud, var.config.default_cloud) : null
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
  k3s               = local.k3s_cloud == "gcp"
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
}
