locals {
  nat_subnets = { for name, subnet in google_compute_subnetwork.subnets : name => subnet if var.cfg.network.subnets.gcp[name].egress == "nat" }
}

resource "google_compute_router" "main" {
  count = length(local.nat_subnets) > 0 ? 1 : 0

  project = var.cfg.gcp.project_id
  name    = "${var.cfg.network.name}-router"
  region  = local.region
  network = google_compute_network.main.id
}

resource "google_compute_router_nat" "main" {
  count = length(local.nat_subnets) > 0 ? 1 : 0

  project                            = var.cfg.gcp.project_id
  name                               = "${var.cfg.network.name}-nat"
  region                             = local.region
  router                             = google_compute_router.main[0].name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  dynamic "subnetwork" {
    for_each = local.nat_subnets
    content {
      name                    = subnetwork.value.id
      source_ip_ranges_to_nat = ["PRIMARY_IP_RANGE"]
    }
  }

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}
