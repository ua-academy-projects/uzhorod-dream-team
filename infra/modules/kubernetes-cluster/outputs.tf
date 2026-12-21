output "cluster" {
  description = "The managed cluster for Ansible and operators: cloud, name, location, private endpoint, resource group (AKS), or null."
  value = var.gcp != null ? {
    cloud                    = "gcp"
    name                     = module.gcp[0].name
    location                 = module.gcp[0].location
    endpoint                 = module.gcp[0].endpoint
    workload_service_account = module.gcp[0].workload_service_account
    resource_group           = null
    } : var.azure != null ? {
    cloud                    = "azure"
    name                     = module.azure[0].name
    location                 = var.azure.location
    endpoint                 = module.azure[0].private_fqdn
    workload_service_account = null
    resource_group           = var.azure.resource_group_name
    } : var.aws != null ? {
    cloud                    = "aws"
    name                     = module.aws[0].name
    location                 = null
    endpoint                 = module.aws[0].endpoint
    workload_service_account = null
    resource_group           = null
  } : null
}

output "azure_cluster_id" {
  description = "AKS resource ID (monitoring alerts), or null."
  value       = try(module.azure[0].id, null)
}

output "azure_log_analytics_workspace_id" {
  description = "Log Analytics workspace of AKS Container Insights, or null."
  value       = try(module.azure[0].log_analytics_workspace_id, null)
}
