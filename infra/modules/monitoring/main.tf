locals {
  managed = try(var.config.kubernetes.managed, false)
  nodes   = { for name, vm in var.config.vms.instances : name => coalesce(vm.cloud, var.config.default_cloud) if vm.kubernetes != null }
  clouds  = distinct(values(local.nodes))

  database_cloud = var.config.database.type == "managed" ? var.config.default_cloud : ""
}

module "gcp" {
  source = "./gcp"
  count  = contains(local.clouds, "gcp") ? 1 : 0

  config   = var.config
  managed  = local.managed
  database = local.database_cloud == "gcp"
}

module "aws" {
  source = "./aws"
  count  = contains(local.clouds, "aws") ? 1 : 0

  config   = var.config
  managed  = local.managed
  database = local.database_cloud == "aws"
}

module "azure" {
  source = "./azure"
  count  = contains(local.clouds, "azure") ? 1 : 0

  config         = var.config
  managed        = local.managed
  database       = local.database_cloud == "azure"
  resource_group = var.azure.resource_group
  location       = var.azure.location
  nodes          = { for name, vm in var.azure.vms : name => vm if contains(keys(local.nodes), name) }
  cluster_id     = var.azure.cluster_id
  workspace_id   = var.azure.workspace_id
  database_id    = var.azure.database_id
}
