locals {
  iap_cidr = "35.235.240.0/20" # Identity-Aware Proxy

  # Source ranges of regional passthrough NLB health checks
  health_check_cidrs = ["35.191.0.0/16", "209.85.152.0/22", "209.85.204.0/22"]
}

# SSH. No target_tags: applies to every VM in the VPC (this also gives IAP SSH to the nodes)
resource "google_compute_firewall" "bastion" {
  name          = "bastion-allow-ssh"
  network       = var.network_name
  direction     = "INGRESS"
  source_ranges = concat([local.iap_cidr], var.bastion_cidrs)

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# Tailscale on the bastion: direct connections from the tailnet (without it everything goes through the DERP relays)
resource "google_compute_firewall" "tailscale" {
  name          = "${var.name}-allow-tailscale"
  network       = var.network_name
  direction     = "INGRESS"
  source_ranges = ["0.0.0.0/0"]
  target_tags   = [var.bastion_tag]

  allow {
    protocol = "udp"
    ports    = [tostring(var.tailscale_port)]
  }
}

# The four rules below are for k3s only (count): GKE creates its own for a managed cluster.

# SSH and API from the bastion to the nodes (also everything from the tailnet: the bastion source-NATs it)
resource "google_compute_firewall" "bastion_to_nodes" {
  count = var.managed ? 0 : 1

  name        = "${var.name}-allow-bastion"
  network     = var.network_name
  direction   = "INGRESS"
  source_tags = [var.bastion_tag]
  target_tags = [var.node_tag]

  allow {
    protocol = "tcp"
    ports    = var.bastion_ports
  }
}

# Traffic inside the cluster
resource "google_compute_firewall" "cluster" {
  count = var.managed ? 0 : 1

  name        = "${var.name}-allow-cluster"
  network     = var.network_name
  direction   = "INGRESS"
  source_tags = [var.node_tag]
  target_tags = [var.node_tag]

  allow {
    protocol = "tcp"
    ports    = var.cluster_tcp_ports
  }

  allow {
    protocol = "udp"
    ports    = var.cluster_udp_ports # flannel VXLAN, wireguard
  }

  allow {
    protocol = "icmp"
  }
}

# Health checks of the passthrough NLBs (internal and external)
resource "google_compute_firewall" "health_check" {
  count = var.managed ? 0 : 1

  name          = "${var.name}-allow-lb-health"
  network       = var.network_name
  direction     = "INGRESS"
  source_ranges = local.health_check_cidrs
  target_tags   = [var.node_tag]

  allow {
    protocol = "tcp"
    ports    = var.health_check_ports
  }
}

# Clients of the external load balancer: passthrough, so the source is the real client address
resource "google_compute_firewall" "ingress" {
  count = var.managed ? 0 : 1

  name          = "${var.name}-allow-ingress"
  network       = var.network_name
  direction     = "INGRESS"
  source_ranges = var.ingress_source_ranges
  target_tags   = [var.ingress_tag]

  allow {
    protocol = "tcp"
    ports    = var.ingress_ports
  }
}

# A database in another cloud: the nodes send it to the bastion (route of the routes module), which forwards it into the tailnet
resource "google_compute_firewall" "forward" {
  count = length(var.forward_cidrs) > 0 ? 1 : 0

  name               = "${var.name}-allow-db-via-bastion"
  network            = var.network_name
  direction          = "INGRESS"
  source_tags        = [var.node_tag]
  target_tags        = [var.bastion_tag]
  destination_ranges = var.forward_cidrs

  allow {
    protocol = "tcp"
    ports    = [tostring(var.database_port)]
  }
}
