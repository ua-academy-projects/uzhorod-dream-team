output "name" {
  value = google_container_cluster.k8s.name
}

output "zone" {
  value = google_container_cluster.k8s.location
}

output "api_address" {
  description = "The API's private address (port 443)"
  value       = google_container_cluster.k8s.private_cluster_config[0].private_endpoint
}
