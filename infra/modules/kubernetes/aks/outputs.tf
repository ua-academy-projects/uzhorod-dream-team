locals {
  c = azurerm_kubernetes_cluster.aks
  n = azurerm_kubernetes_cluster.aks.network_profile[0]
}

output "cluster" {
  value = {
    cloud       = "azure"
    name        = local.c.name
    location    = var.location
    endpoint    = local.c.fqdn
    oidc_issuer = local.c.oidc_issuer_url
  }
}

output "cluster_name" {
  value = local.c.name
}

output "sku_tier" {
  value = local.c.sku_tier
}

output "automatic_upgrade_channel" {
  value = local.c.automatic_upgrade_channel
}

output "network_plugin_mode" {
  value = local.n.network_plugin_mode
}

output "network_data_plane" {
  value = local.n.network_data_plane
}

output "outbound_type" {
  value = local.n.outbound_type
}

output "pod_cidr" {
  value = local.n.pod_cidr
}

output "service_cidr" {
  value = local.n.service_cidr
}

output "dns_service_ip" {
  value = local.n.dns_service_ip
}

output "private_cluster_enabled" {
  value = local.c.private_cluster_enabled
}

output "private_cluster_public_fqdn_enabled" {
  value = local.c.private_cluster_public_fqdn_enabled
}

output "private_dns_zone_id" {
  value = local.c.private_dns_zone_id
}

output "vnet_integration" {
  value = local.c.api_server_access_profile[0].virtual_network_integration_enabled
}

output "oidc_issuer_enabled" {
  value = local.c.oidc_issuer_enabled
}

output "workload_identity_enabled" {
  value = local.c.workload_identity_enabled
}

output "node_count" {
  value = local.c.default_node_pool[0].node_count
}

output "vm_size" {
  value = local.c.default_node_pool[0].vm_size
}

output "network_role" {
  value = azurerm_role_assignment.network.role_definition_name
}

output "apiserver_subnet_id" {
  value = local.c.api_server_access_profile[0].subnet_id
}

output "id" {
  value = local.c.id
}

output "workspace_id" {
  value = one(azurerm_log_analytics_workspace.logs[*].id)
}

output "workspace_name" {
  value = one(azurerm_log_analytics_workspace.logs[*].name)
}

output "oms_agent" {
  value = length(local.c.oms_agent) > 0
}

output "dcr_namespaces" {
  value = var.monitoring ? local.insights_namespaces : []
}
