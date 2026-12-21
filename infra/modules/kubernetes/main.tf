locals {
  managed  = try(var.config.kubernetes.managed, false)
  defaults = var.config.vms.defaults

  workers = {
    for name, vm in var.config.vms.instances : name => merge(vm, { cloud = coalesce(vm.cloud, var.config.default_cloud) })
    if local.managed && vm.kubernetes == "worker"
  }

  nodes = {
    for name, vm in local.workers : name => {
      cloud     = vm.cloud
      size      = var.config.clouds[vm.cloud].vms.sizes[coalesce(vm.size, local.defaults.size)]
      disk_type = var.config.clouds[vm.cloud].vms.disk_types[coalesce(vm.disk_type, local.defaults.disk_type)]
      disk_gb   = max(coalesce(vm.disk_gb, local.defaults.disk_gb), 30)
      roles     = distinct([for permission in concat(local.defaults.permissions, vm.permissions) : var.config.clouds[vm.cloud].iam.permissions[permission]])
      secrets   = vm.secrets
    }
  }

  clouds = distinct([for node in values(local.nodes) : node.cloud])
}

module "gcp" {
  source = "./gcp"
  count  = contains(local.clouds, "gcp") ? 1 : 0

  config     = var.config
  zone       = var.config.clouds.gcp.location.zones[var.config.zone]
  network    = var.config.clouds.gcp.network
  network_id = var.networks.gcp.network_id
  subnet_id  = var.networks.gcp.subnet_id
  nodes      = { for name, node in local.nodes : name => node if node.cloud == "gcp" }
  secret_ids = lookup(var.secrets, "gcp", {})
  firewall   = try(var.firewall.gcp.vm, [])
}

module "aws" {
  source = "./aws"
  count  = contains(local.clouds, "aws") ? 1 : 0

  config         = var.config
  network_id     = var.networks.aws.network_id
  vpc_cidr       = var.config.clouds.aws.network.vpc_cidr
  subnet_ids     = var.networks.aws.database_subnet_ids
  node_subnet_id = var.networks.aws.subnet_id
  nodes          = { for name, node in local.nodes : name => node if node.cloud == "aws" }
  secret_ids     = lookup(var.secrets, "aws", {})
}

module "azure" {
  source = "./azure"
  count  = contains(local.clouds, "azure") ? 1 : 0

  config         = var.config
  zone           = var.config.clouds.azure.location.zones[var.config.zone]
  network        = var.config.clouds.azure.network
  subnet_id      = var.networks.azure.subnet_id
  resource_group = var.networks.azure.resource_group
  location       = var.networks.azure.location
  nodes          = { for name, node in local.nodes : name => node if node.cloud == "azure" }
  secret_ids     = lookup(var.secrets, "azure", {})
}
