locals {
  service_tags = sort(distinct(flatten([for vm in values(var.vms) : tolist(vm.groups)])))

  local_cidrs = sort([for subnet in var.cfg.network.subnets.gcp : subnet.cidr])

  firewall_rules = {
    for name, rule in var.cfg.network.firewall_rules : name => {
      target_groups = rule.target_groups
      ports         = rule.ports
      protocol      = rule.protocol
      source_ranges = sort(distinct(concat(
        tolist(rule.source_ranges),
        flatten([for group in rule.source_groups : lookup(var.group_ranges, group, [])]),
      )))
    }
  }
}

data "google_netblock_ip_ranges" "iap" {
  range_type = "iap-forwarders"
}

resource "google_compute_firewall" "ssh_bastion" {
  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.name_prefix}-ssh-bastion"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_tags = ["bastion"]
  target_tags = local.service_tags

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "ssh_iap" {
  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.name_prefix}-ssh-iap"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_ranges = data.google_netblock_ip_ranges.iap.cidr_blocks_ipv4
  target_tags   = ["bastion"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "tailscale_direct" {
  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.name_prefix}-tailscale-direct"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["bastion"]

  allow {
    protocol = "udp"
    ports    = ["41641"]
  }
}

resource "google_compute_firewall" "bastion_forward" {
  count = length(var.remote_cidrs) > 0 ? 1 : 0

  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.name_prefix}-bastion-forward"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_ranges      = local.local_cidrs
  destination_ranges = sort(values(var.remote_cidrs))
  target_tags        = ["bastion"]

  allow {
    protocol = "all"
  }
}

resource "google_compute_firewall" "ingress" {
  for_each = local.firewall_rules

  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.name_prefix}-${each.key}"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_ranges = each.value.source_ranges
  target_tags   = sort(tolist(each.value.target_groups))

  lifecycle {
    precondition {
      condition     = length(each.value.source_ranges) > 0
      error_message = "Firewall rule ${each.key} resolves to no source ranges, which GCP would treat as 0.0.0.0/0."
    }
  }

  allow {
    protocol = each.value.protocol
    ports    = sort([for port in each.value.ports : tostring(port)])
  }
}
