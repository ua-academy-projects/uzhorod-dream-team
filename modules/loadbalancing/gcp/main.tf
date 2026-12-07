# INTERNAL LB: passthrough NLB with a static address in front of the k8s API (control planes)

resource "google_compute_address" "api" {
  name         = "${var.name}-api"
  address_type = "INTERNAL"
  region       = var.region
  subnetwork   = var.subnet_ids["private"]
  address      = var.internal.address
}

# An unmanaged instance group per zone, with the instances of the internal role
resource "google_compute_instance_group" "api" {
  for_each = toset([for s in values(var.servers) : s.zone if s.role == var.internal.role])

  name      = "${var.name}-api-${each.key}"
  zone      = each.key
  instances = [for s in values(var.servers) : s.self_link if s.zone == each.key && s.role == var.internal.role]
}

resource "google_compute_region_health_check" "api" {
  name   = "${var.name}-api"
  region = var.region

  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 3
  unhealthy_threshold = 3

  tcp_health_check {
    port = var.internal.health_check_port
  }
}

resource "google_compute_region_backend_service" "api" {
  name                  = "${var.name}-api"
  region                = var.region
  protocol              = "TCP"
  load_balancing_scheme = "INTERNAL"
  health_checks         = [google_compute_region_health_check.api.id]

  dynamic "backend" {
    for_each = google_compute_instance_group.api

    content {
      group          = backend.value.self_link
      balancing_mode = "CONNECTION"
    }
  }
}

resource "google_compute_forwarding_rule" "api" {
  name                  = "${var.name}-api"
  region                = var.region
  load_balancing_scheme = "INTERNAL"
  ip_protocol           = "TCP"
  ports                 = var.internal.ports
  ip_address            = google_compute_address.api.address
  backend_service       = google_compute_region_backend_service.api.id
  subnetwork            = var.subnet_ids["private"]
}

# EXTERNAL LB: regional passthrough NLB in front of the ingress (worker nodes).
# TLS is not terminated here: Traefik and cert-manager do it in the cluster, and the client address reaches the node.

resource "google_compute_address" "ingress" {
  name         = "${var.name}-ingress"
  address_type = "EXTERNAL"
  region       = var.region
}

# An unmanaged instance group per zone, with the instances of the external role
resource "google_compute_instance_group" "ingress" {
  for_each = toset([for s in values(var.servers) : s.zone if s.role == var.external.role])

  name      = "${var.name}-ingress-${each.key}"
  zone      = each.key
  instances = [for s in values(var.servers) : s.self_link if s.zone == each.key && s.role == var.external.role]
}

resource "google_compute_region_health_check" "ingress" {
  name   = "${var.name}-ingress"
  region = var.region

  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 3
  unhealthy_threshold = 3

  tcp_health_check {
    port = var.external.health_check_port
  }
}

resource "google_compute_region_backend_service" "ingress" {
  name                  = "${var.name}-ingress"
  region                = var.region
  protocol              = "TCP"
  load_balancing_scheme = "EXTERNAL"
  health_checks         = [google_compute_region_health_check.ingress.id]

  dynamic "backend" {
    for_each = google_compute_instance_group.ingress

    content {
      group          = backend.value.self_link
      balancing_mode = "CONNECTION"
    }
  }
}

resource "google_compute_forwarding_rule" "ingress" {
  name                  = "${var.name}-ingress"
  region                = var.region
  load_balancing_scheme = "EXTERNAL"
  ip_protocol           = "TCP"
  ports                 = var.external.ports
  ip_address            = google_compute_address.ingress.address
  backend_service       = google_compute_region_backend_service.ingress.id
}
