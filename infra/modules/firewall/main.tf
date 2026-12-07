locals {
  iap_range = "35.235.240.0/20"
}

resource "google_compute_firewall" "ssh_bastion" {
  name          = "${var.config.project.name_prefix}-allow-ssh-bastion"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = var.config.access.admin_cidrs
  target_tags   = ["bastion"]

  allow {
    protocol = "tcp"
    ports    = [tostring(var.config.access.ssh_port)]
  }
}

resource "google_compute_firewall" "ssh_internal" {
  name        = "${var.config.project.name_prefix}-allow-ssh-from-bastion"
  network     = var.network_id
  direction   = "INGRESS"
  source_tags = ["bastion"]
  target_tags = ["internal"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "ssh_iap" {
  name          = "${var.config.project.name_prefix}-allow-ssh-from-iap"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = [local.iap_range]
  target_tags   = ["internal"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "ssh_iap_bastion" {
  name          = "${var.config.project.name_prefix}-allow-ssh-bastion-from-iap"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = [local.iap_range]
  target_tags   = ["bastion"]

  allow {
    protocol = "tcp"
    ports    = [tostring(var.config.access.ssh_port)]
  }
}

resource "google_compute_firewall" "k3s_nodes" {
  name        = "${var.config.project.name_prefix}-allow-k3s-nodes"
  network     = var.network_id
  direction   = "INGRESS"
  source_tags = ["k3s"]
  target_tags = ["k3s"]

  allow {
    protocol = "tcp"
    ports    = ["10250"]
  }

  allow {
    protocol = "udp"
    ports    = ["8472"]
  }
}

resource "google_compute_firewall" "k3s_api" {
  name        = "${var.config.project.name_prefix}-allow-k3s-api"
  network     = var.network_id
  direction   = "INGRESS"
  source_tags = ["k3s"]
  target_tags = ["k3s-server"]

  allow {
    protocol = "tcp"
    ports    = ["6443"]
  }
}

resource "google_compute_firewall" "k3s_etcd" {
  name        = "${var.config.project.name_prefix}-allow-k3s-etcd"
  network     = var.network_id
  direction   = "INGRESS"
  source_tags = ["k3s-server"]
  target_tags = ["k3s-server"]

  allow {
    protocol = "tcp"
    ports    = ["2379-2380"]
  }
}

resource "google_compute_firewall" "k3s_api_from_bastion" {
  name        = "${var.config.project.name_prefix}-allow-k3s-api-from-bastion"
  network     = var.network_id
  direction   = "INGRESS"
  source_tags = ["bastion"]
  target_tags = ["k3s-server"]

  allow {
    protocol = "tcp"
    ports    = ["6443"]
  }
}

resource "google_compute_firewall" "k3s_api_health_check" {
  name          = "${var.config.project.name_prefix}-allow-k3s-api-health-check"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  target_tags   = ["k3s-server"]

  allow {
    protocol = "tcp"
    ports    = ["6443"]
  }
}
