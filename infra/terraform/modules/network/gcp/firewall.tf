locals {
  iap_cidr     = "35.235.240.0/20"
  service_tags = sort(distinct(flatten([for vm in values(local.vms) : tolist(vm.groups)])))

  local_cidrs  = sort([for subnet in var.cfg.network.subnets.gcp : subnet.cidr])
  remote_cidrs = flatten([for provider, subnets in var.cfg.network.subnets : [for subnet in values(subnets) : subnet.cidr] if provider != "gcp"])

  remote_vms = { for name, vm in var.cfg.vm.instances : name => vm if coalesce(vm.provider, var.cfg.provider) != "gcp" }

  remote_sources = {
    for rule_name, rule in var.cfg.network.firewall_rules : rule_name => sort([
      for vm in local.remote_vms : "${vm.private_ip}/32" if length(setintersection(vm.groups, rule.source_groups)) > 0
    ])
  }
}

resource "google_compute_firewall" "ssh_bastion" {
  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.network.name}-ssh-bastion"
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
  name      = "${var.cfg.network.name}-ssh-iap"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_ranges = [local.iap_cidr]
  target_tags   = ["bastion"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "tailscale_direct" {
  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.network.name}-tailscale-direct"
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
  count = length(local.remote_cidrs) > 0 ? 1 : 0

  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.network.name}-bastion-forward"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_ranges      = local.local_cidrs
  destination_ranges = sort(local.remote_cidrs)
  target_tags        = ["bastion"]

  allow {
    protocol = "all"
  }
}

data "cloudflare_ip_ranges" "proxy" {}

resource "google_compute_firewall" "ingress" {
  for_each = var.cfg.network.firewall_rules

  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.network.name}-${each.key}"
  network   = google_compute_network.main.id
  direction = "INGRESS"

  source_ranges = (
    each.value.cloudflare_only ? sort(data.cloudflare_ip_ranges.proxy.ipv4_cidrs)
    : length(each.value.source_ranges) + length(local.remote_sources[each.key]) > 0 ? sort(concat(tolist(each.value.source_ranges), local.remote_sources[each.key]))
    : null
  )
  source_tags = length(each.value.source_groups) > 0 ? sort(tolist(each.value.source_groups)) : null
  target_tags = sort(tolist(each.value.target_groups))

  allow {
    protocol = "tcp"
    ports    = sort([for port in each.value.ports : tostring(port)])
  }
}
