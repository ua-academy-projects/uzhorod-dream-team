resource "google_compute_address" "endpoint" {
  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.managed_sql.name}-psc"
  region       = var.cfg.gcp.region
  address_type = "INTERNAL"
  subnetwork   = var.network.subnetwork_id
}

resource "google_compute_forwarding_rule" "endpoint" {
  project               = var.cfg.gcp.project_id
  name                  = "${var.cfg.managed_sql.name}-psc"
  region                = var.cfg.gcp.region
  network               = var.network.network_id
  ip_address            = google_compute_address.endpoint.self_link
  target                = google_sql_database_instance.main.psc_service_attachment_link
  load_balancing_scheme = ""
}

