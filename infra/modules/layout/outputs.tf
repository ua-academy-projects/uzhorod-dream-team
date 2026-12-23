output "vm_cloud" {
  value = local.vm_cloud
}

output "vm_keys" {
  value = local.vm_keys
}

output "server_keys" {
  value = local.server_keys
}

output "agent_keys" {
  value = local.agent_keys
}

output "roles" {
  value = local.roles
}

output "clouds_used" {
  value = local.clouds_used
}

output "bastion_clouds" {
  value = local.bastion_clouds
}

output "nat_clouds" {
  value = local.nat_clouds
}

output "locations" {
  value = local.locations
}

output "vm_specs" {
  value = local.vm_specs
}

output "bastion_specs" {
  value = local.bastion_specs
}

output "subnets" {
  value = local.subnets
}

output "routed_cidrs" {
  value = local.routed_cidrs
}

output "peer_node_cidrs" {
  value = local.peer_node_cidrs
}

output "bastion_subnets" {
  value = local.bastion_subnets
}

output "kubernetes" {
  value = local.kubernetes
}

output "azure_resource_providers" {
  value = concat(["Microsoft.KeyVault"], try(local.kubernetes.cloud, "") == "azure" ? ["Microsoft.ContainerService", "Microsoft.OperationalInsights", "Microsoft.Insights", "Microsoft.AlertsManagement"] : [])
}

output "routes" {
  value = local.routes
}
