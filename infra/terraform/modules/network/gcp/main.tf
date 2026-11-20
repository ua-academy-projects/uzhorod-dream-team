resource "google_compute_network" "main" {
  project                 = var.cfg.gcp.project_id
  name                    = var.cfg.network.name
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "subnets" {
  for_each = var.cfg.network.subnets.gcp

  project                  = var.cfg.gcp.project_id
  name                     = "${var.cfg.network.name}-${each.key}"
  region                   = local.region
  network                  = google_compute_network.main.id
  ip_cidr_range            = each.value.cidr
  private_ip_google_access = true
}
