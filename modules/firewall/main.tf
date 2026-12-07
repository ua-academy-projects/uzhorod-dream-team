module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name                  = var.name
  network_name          = var.networks.gcp != null ? var.networks.gcp.name : null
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
