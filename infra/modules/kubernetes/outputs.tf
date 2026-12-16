output "by_cloud" {
  description = "cloud => its managed cluster: { name, zone, api_address }; empty with k3s"
  value       = { for cluster in module.gcp : "gcp" => cluster }
}

output "names" {
  description = "cloud => the name of its managed cluster (modules/vm puts the workers' node pools into it)"
  value       = { for cluster in module.gcp : "gcp" => cluster.name }
}
