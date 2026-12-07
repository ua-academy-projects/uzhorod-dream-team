output "ip" {
  value = google_compute_address.public.address
}

output "instance_group" {
  value = google_compute_instance_group.agents.name
}

output "backend_keys" {
  value = toset(keys(var.instances))
}

output "address" {
  value = {
    name         = google_compute_address.public.name
    address_type = google_compute_address.public.address_type
    region       = google_compute_address.public.region
  }
}

output "forwarding_rule" {
  value = {
    name                  = google_compute_forwarding_rule.public.name
    load_balancing_scheme = google_compute_forwarding_rule.public.load_balancing_scheme
    ip_protocol           = google_compute_forwarding_rule.public.ip_protocol
    ports                 = google_compute_forwarding_rule.public.ports
  }
}

output "health_check_port" {
  value = google_compute_region_health_check.public.tcp_health_check[0].port
}

output "backend_scheme" {
  value = google_compute_region_backend_service.public.load_balancing_scheme
}

output "backend_protocol" {
  value = google_compute_region_backend_service.public.protocol
}

output "firewall" {
  value = {
    source_ranges = google_compute_firewall.public.source_ranges
    target_tags   = google_compute_firewall.public.target_tags
    protocol      = one(google_compute_firewall.public.allow).protocol
    ports         = one(google_compute_firewall.public.allow).ports
  }
}
