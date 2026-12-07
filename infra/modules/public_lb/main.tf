locals {
  name = "${var.config.project.name_prefix}-public"
}

resource "google_compute_address" "public" {
  name         = local.name
  region       = var.config.project.region
  address_type = "EXTERNAL"
}

resource "google_compute_instance_group" "agents" {
  name      = "${var.config.project.name_prefix}-agents"
  zone      = var.config.project.zone
  network   = var.network_id
  instances = values(var.instances)
}

resource "google_compute_region_health_check" "public" {
  name                = local.name
  region              = var.config.project.region
  check_interval_sec  = 5
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 2

  tcp_health_check {
    port = 443
  }
}

resource "google_compute_region_backend_service" "public" {
  name                  = local.name
  region                = var.config.project.region
  load_balancing_scheme = "EXTERNAL"
  protocol              = "TCP"
  health_checks         = [google_compute_region_health_check.public.id]

  backend {
    group          = google_compute_instance_group.agents.id
    balancing_mode = "CONNECTION"
  }
}

resource "google_compute_forwarding_rule" "public" {
  name                  = local.name
  region                = var.config.project.region
  load_balancing_scheme = "EXTERNAL"
  ip_protocol           = "TCP"
  ports                 = ["443"]
  ip_address            = google_compute_address.public.address
  backend_service       = google_compute_region_backend_service.public.id
}

resource "google_compute_firewall" "public" {
  name          = "${var.config.project.name_prefix}-allow-https-public"
  network       = var.network_id
  direction     = "INGRESS"
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["k3s-agent"]

  allow {
    protocol = "tcp"
    ports    = ["443"]
  }
}
