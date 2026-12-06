data "google_netblock_ip_ranges" "health_checkers" {
  for_each = toset(["health-checkers", "legacy-health-checkers"])

  range_type = each.key
}

resource "google_compute_firewall" "health_check" {
  for_each = local.load_balancers

  project   = var.cfg.gcp.project_id
  name      = "${var.cfg.name_prefix}-${each.key}-health-check"
  network   = var.network.network_id
  direction = "INGRESS"

  source_ranges = sort(data.google_netblock_ip_ranges.health_checkers[each.value.scheme == "INTERNAL" ? "health-checkers" : "legacy-health-checkers"].cidr_blocks_ipv4)
  target_tags   = each.value.groups

  allow {
    protocol = "tcp"
    ports    = [tostring(each.value.health.port)]
  }
}
