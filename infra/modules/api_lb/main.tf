locals {
  name = "${var.config.project.name_prefix}-k3s-api"
}

resource "google_compute_instance_group" "servers" {
  name      = "${var.config.project.name_prefix}-k3s-servers"
  zone      = var.config.project.zone
  network   = var.network_id
  instances = values(var.instances)
}

resource "google_compute_region_health_check" "api" {
  name                = local.name
  region              = var.config.project.region
  check_interval_sec  = 5
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 2

  tcp_health_check {
    port = 6443
  }
}

resource "google_compute_region_backend_service" "api" {
  name                  = local.name
  region                = var.config.project.region
  load_balancing_scheme = "INTERNAL"
  protocol              = "TCP"
  health_checks         = [google_compute_region_health_check.api.id]

  backend {
    group          = google_compute_instance_group.servers.id
    balancing_mode = "CONNECTION"
  }
}

resource "google_compute_forwarding_rule" "api" {
  name                  = local.name
  region                = var.config.project.region
  load_balancing_scheme = "INTERNAL"
  ip_protocol           = "TCP"
  ports                 = ["6443"]
  ip_address            = var.ip
  network               = var.network_id
  subnetwork            = var.subnetwork_id
  backend_service       = google_compute_region_backend_service.api.id
}
