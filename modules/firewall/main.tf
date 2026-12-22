module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name                  = var.name
  managed               = var.managed
  network_name          = var.networks.gcp != null ? var.networks.gcp.name : null
  forward_cidrs         = try(var.database.forward.cloud, "") == "gcp" ? var.database.forward.cidrs : []
  database_port         = var.database.port
  bastion_cidrs         = var.bastion_cidrs
  bastion_ports         = var.bastion_ports
  tailscale_port        = var.tailscale_port
  cluster_tcp_ports     = var.cluster_tcp_ports
  cluster_udp_ports     = var.cluster_udp_ports
  health_check_ports    = var.health_check_ports
  ingress_tag           = var.ingress_tag
  ingress_ports         = var.ingress_ports
  ingress_source_ranges = var.ingress_source_ranges
  node_tag              = var.node_tag
  bastion_tag           = var.bastion_tag
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name                  = var.name
  vpc_id                = var.networks.aws != null ? var.networks.aws.id : null
  vpc_cidr              = var.networks.aws != null ? var.networks.aws.cidr : null
  managed               = var.managed
  eks                   = var.managed_cloud == "aws"
  forward_cidrs         = try(var.database.forward.cloud, "") == "aws" ? var.database.forward.cidrs : []
  database_port         = var.database.port
  bastion_cidrs         = var.bastion_cidrs
  bastion_ports         = var.bastion_ports
  tailscale_port        = var.tailscale_port
  cluster_tcp_ports     = var.cluster_tcp_ports
  cluster_udp_ports     = var.cluster_udp_ports
  lb_ports              = var.lb_ports
  health_check_ports    = var.health_check_ports
  ingress_tag           = var.ingress_tag
  ingress_ports         = var.ingress_ports
  ingress_source_ranges = var.ingress_source_ranges
  node_tag              = var.node_tag
  bastion_tag           = var.bastion_tag
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  name                  = var.name
  region                = var.networks.azure != null ? var.networks.azure.region : null
  resource_group_name   = var.networks.azure != null ? var.networks.azure.resource_group_name : null
  subnet_ids            = var.networks.azure != null ? var.networks.azure.subnet_ids : {}
  managed               = var.managed_cloud == "azure"
  private_cidr          = var.networks.azure != null ? var.networks.azure.private_cidr : null
  pod_cidr              = var.pod_cidr
  ingress_address       = try(var.networks.azure.ingress.address, null)
  forward_cidrs         = try(var.database.forward.cloud, "") == "azure" ? var.database.forward.cidrs : []
  database_port         = var.database.port
  database_cidrs        = var.database.enabled && var.database.cloud == "azure" ? var.database.cidrs : []
  database_clients      = var.database.clients
  bastion_cidrs         = var.bastion_cidrs
  bastion_ports         = var.bastion_ports
  tailscale_port        = var.tailscale_port
  cluster_tcp_ports     = var.cluster_tcp_ports
  cluster_udp_ports     = var.cluster_udp_ports
  health_check_ports    = var.health_check_ports
  ingress_tag           = var.ingress_tag
  ingress_ports         = var.ingress_ports
  ingress_source_ranges = var.ingress_source_ranges
  node_tag              = var.node_tag
  bastion_tag           = var.bastion_tag
}
