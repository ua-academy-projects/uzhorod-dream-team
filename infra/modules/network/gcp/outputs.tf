output "network_id" {
  value = google_compute_network.vpc.id
}

output "network_name" {
  value = google_compute_network.vpc.name
}

output "subnetwork_id" {
  value = google_compute_subnetwork.nodes.id
}

output "psa_connection_id" {
  value = one(google_service_networking_connection.psa[*].id)
}

output "psa_peering" {
  value = one(google_service_networking_connection.psa[*].peering)
}

output "ips" {
  value = { for k, a in google_compute_address.internal : k => a.address }
}

output "subnet_cidr" {
  value = google_compute_subnetwork.nodes.ip_cidr_range
}

output "secondary_ranges" {
  value = { for r in google_compute_subnetwork.nodes.secondary_ip_range : r.range_name => r.ip_cidr_range }
}

output "pods_range_name" {
  value = length(var.secondary_ranges) > 0 ? "${var.name_prefix}-pods" : null
}

output "services_range_name" {
  value = length(var.secondary_ranges) > 0 ? "${var.name_prefix}-services" : null
}
