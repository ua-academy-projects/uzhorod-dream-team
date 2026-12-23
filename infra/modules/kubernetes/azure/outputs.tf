output "name" {
  value = azurerm_kubernetes_cluster.k8s.name
}

output "zone" {
  value = var.zone
}

output "api_address" {
  description = "The API's name: public DNS gives its private address (through the bastion's Tailscale)"
  value       = azurerm_kubernetes_cluster.k8s.fqdn
}

output "id" {
  value = azurerm_kubernetes_cluster.k8s.id
}

output "workspace_id" {
  description = "The Log Analytics workspace with the cluster's events and pods"
  value       = azurerm_log_analytics_workspace.insights.id
}
