output "network_id" {
  description = "VPC ID"
  value       = google_compute_network.analyzer.id
}

output "subnet_id" {
  description = "Subnetwork ID"
  value       = google_compute_subnetwork.analyzer.id
}

output "kubernetes_range_names" {
  description = "Names of the GKE pod and service secondary ranges, or null."
  value       = length(local.kubernetes_ranges) == 0 ? null : { pods = local.kubernetes_ranges[0].name, services = local.kubernetes_ranges[1].name }
}
