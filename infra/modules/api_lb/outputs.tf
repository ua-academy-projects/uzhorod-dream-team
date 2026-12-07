output "ip" {
  value = google_compute_forwarding_rule.api.ip_address
}

output "backend_keys" {
  value = toset(keys(var.instances))
}

output "forwarding_rule" {
  value = {
    name                  = google_compute_forwarding_rule.api.name
    load_balancing_scheme = google_compute_forwarding_rule.api.load_balancing_scheme
    ip_protocol           = google_compute_forwarding_rule.api.ip_protocol
    ports                 = google_compute_forwarding_rule.api.ports
    ip_address            = google_compute_forwarding_rule.api.ip_address
  }
}

output "health_check_port" {
  value = google_compute_region_health_check.api.tcp_health_check[0].port
}

output "backend_scheme" {
  value = google_compute_region_backend_service.api.load_balancing_scheme
}

output "backend_protocol" {
  value = google_compute_region_backend_service.api.protocol
}
