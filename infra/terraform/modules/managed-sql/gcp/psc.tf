resource "google_compute_address" "endpoint" {
  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.managed_sql.name}-psc"
  region       = local.region
  address_type = "INTERNAL"
  subnetwork   = var.network.subnetwork_ids[coalesce(var.cfg.managed_sql.subnet, var.cfg.vm.defaults.gcp.subnet, var.cfg.vm.defaults.subnet)]
}

resource "google_compute_forwarding_rule" "endpoint" {
  project               = var.cfg.gcp.project_id
  name                  = "${var.cfg.managed_sql.name}-psc"
  region                = local.region
  network               = var.network.network_id
  ip_address            = google_compute_address.endpoint.self_link
  target                = google_sql_database_instance.main.psc_service_attachment_link
  load_balancing_scheme = ""
}

