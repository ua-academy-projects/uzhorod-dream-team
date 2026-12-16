locals {
  name = var.config.prefix

  tags = {
    bastion = "bastion"
    k3s     = "k3s"
  }
}

resource "google_compute_firewall" "ssh_to_bastion" {
  name          = "${local.name}-ssh-to-bastion"
  network       = var.network_id
  source_ranges = var.ssh_allowed_cidrs
  target_tags   = [local.tags.bastion]

  allow {
    protocol = "tcp"
    ports    = [tostring(var.config.ssh.bastion_port)]
  }
}

resource "google_compute_firewall" "ssh_from_bastion" {
  name        = "${local.name}-ssh-from-bastion"
  network     = var.network_id
  source_tags = [local.tags.bastion]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "internal" {
  name          = "${local.name}-internal"
  network       = var.network_id
  source_ranges = concat([var.subnet_cidr], var.peer_cidrs, var.pods_cidrs)

  allow {
    protocol = "tcp"
    ports    = var.internal_ports
  }
  allow {
    protocol = "icmp"
  }
}

resource "google_compute_firewall" "to_other_clouds" {
  count         = length(var.peer_cidrs) > 0 ? 1 : 0
  name          = "${local.name}-to-other-clouds"
  network       = var.network_id
  source_ranges = [var.subnet_cidr]
  target_tags   = [local.tags.bastion]

  allow {
    protocol = "all"
  }
}

resource "google_compute_firewall" "k3s_nodes" {
  count         = var.k3s ? 1 : 0
  name          = "${local.name}-k3s-nodes"
  network       = var.network_id
  source_ranges = [var.subnet_cidr]
  target_tags   = [local.tags.k3s]

  allow {
    protocol = "tcp"
    ports    = ["6443", "2379-2380", "10250"]
  }
  allow {
    protocol = "udp"
    ports    = ["8472"]
  }
}

resource "google_compute_firewall" "k3s_health_checks" {
  count         = var.k3s ? 1 : 0
  name          = "${local.name}-k3s-health-checks"
  network       = var.network_id
  source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  target_tags   = [local.tags.k3s]

  allow {
    protocol = "tcp"
    ports    = ["6443"]
  }
}
