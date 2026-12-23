output "bastion" {
  value = {
    name        = google_compute_instance.bastion.name
    internal_ip = var.spec.ip
    external_ip = google_compute_address.external.address
  }
}

output "routes" {
  value = [for r in google_compute_route.to_peer : { dest = r.dest_range, tags = r.tags, priority = r.priority }]
}

output "peering_export" {
  value = length(google_compute_network_peering_routes_config.psa) > 0
}
