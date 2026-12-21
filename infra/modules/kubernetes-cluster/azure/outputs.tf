output "name" {
  description = "Cluster name."
  value       = azurerm_kubernetes_cluster.main.name
}

output "id" {
  description = "Cluster resource ID (metric alerts are scoped to it)."
  value       = azurerm_kubernetes_cluster.main.id
}

output "private_fqdn" {
  description = "API server name; resolves to the private address, reachable from the VNet."
  value       = azurerm_kubernetes_cluster.main.private_fqdn
}

output "log_analytics_workspace_id" {
  description = "Workspace with the Container Insights data."
  value       = azurerm_log_analytics_workspace.cluster.id
}

output "oidc_issuer_url" {
  description = "OIDC issuer for workload identity federation."
  value       = azurerm_kubernetes_cluster.main.oidc_issuer_url
}
