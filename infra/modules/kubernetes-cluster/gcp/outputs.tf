output "name" {
  description = "Cluster name."
  value       = google_container_cluster.main.name
}

output "location" {
  description = "Cluster zone."
  value       = google_container_cluster.main.location
}

output "endpoint" {
  description = "Private API endpoint."
  value       = google_container_cluster.main.private_cluster_config[0].private_endpoint
}

output "workload_service_account" {
  description = "Google service account the pods act as (annotate their Kubernetes service accounts with it)."
  value       = google_service_account.workload.email
}
