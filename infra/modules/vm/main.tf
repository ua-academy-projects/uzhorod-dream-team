locals {
  clouds   = var.config.clouds
  defaults = var.config.vms.defaults

  postgres_vm = var.config.database.type == "vm" ? var.config.database.vm : ""
  managed     = try(var.config.kubernetes.managed, false)

  ssh_key = trimspace(file(pathexpand("${var.config.ssh.key_file}.pub")))

  bastion_clouds  = keys(var.networks)
  bastion_secrets = ["ssh-host-key", "tailscale-auth-key"]

  peers = {
    for cloud in local.bastion_clouds : cloud => [for other in local.bastion_clouds : local.clouds[other].network.subnet_cidr if other != cloud]
  }

  placed = merge(
    {
      for name, vm in var.config.vms.instances : "${coalesce(vm.cloud, var.config.default_cloud)}/${name}" => {
        name        = name
        cloud       = coalesce(vm.cloud, var.config.default_cloud)
        ip_index    = vm.ip_index
        bastion     = false
        size        = vm.size
        disk_type   = vm.disk_type
        disk_gb     = vm.disk_gb
        os          = vm.os
        permissions = vm.permissions
        kubernetes  = vm.kubernetes
        secrets = distinct(concat(vm.secrets, name == local.postgres_vm ? ["db-password"] : []))
      }
    },
    {
      for cloud in local.bastion_clouds : "${cloud}/bastion" => {
        name        = "bastion"
        cloud       = cloud
        ip_index    = var.config.vms.bastion.ip_index
        bastion     = true
        size        = var.config.vms.bastion.size
        disk_type   = var.config.vms.bastion.disk_type
        disk_gb     = var.config.vms.bastion.disk_gb
        os          = var.config.vms.bastion.os
        permissions = tolist([])
        kubernetes  = null
        secrets     = local.bastion_secrets
      }
    },
  )

  vms = {
    for key, vm in local.placed : key => {
      name       = vm.name
      cloud      = vm.cloud
      ip_index   = vm.ip_index
      bastion    = vm.bastion
      size       = local.clouds[vm.cloud].vms.sizes[coalesce(vm.size, local.defaults.size)]
      disk_type  = local.clouds[vm.cloud].vms.disk_types[coalesce(vm.disk_type, local.defaults.disk_type)]
      disk_gb    = coalesce(vm.disk_gb, local.defaults.disk_gb)
      image      = local.clouds[vm.cloud].vms.os[coalesce(vm.os, local.defaults.os)]
      roles      = distinct([for permission in concat(local.defaults.permissions, vm.permissions) : local.clouds[vm.cloud].iam.permissions[permission]])
      secrets    = vm.secrets
      kubernetes = vm.kubernetes
      node       = local.managed && vm.kubernetes == "worker"
    }
  }
}

module "gcp" {
  source   = "./gcp"
  for_each = { for key, vm in local.vms : vm.name => vm if vm.cloud == "gcp" }

  config      = var.config
  name        = each.key
  vm          = each.value
  region      = local.clouds.gcp.location.regions[var.config.region]
  zone        = local.clouds.gcp.location.zones[var.config.zone]
  subnet_cidr = local.clouds.gcp.network.subnet_cidr
  network_id  = var.networks.gcp.network_id
  subnet_id   = var.networks.gcp.subnet_id
  firewall   = concat(var.firewall.gcp[each.value.bastion ? "bastion" : "vm"], each.value.kubernetes != null ? var.firewall.gcp.k3s : [])
  secret_ids = { for secret in each.value.secrets : secret => var.secrets.gcp[secret] }
  peer_cidrs = local.peers.gcp
  ssh_key    = local.ssh_key
  cluster    = each.value.node ? lookup(var.clusters, "gcp", null) : null
}

module "aws" {
  source   = "./aws"
  for_each = { for key, vm in local.vms : vm.name => vm if vm.cloud == "aws" }

  config                 = var.config
  name                   = each.key
  vm                     = each.value
  region                 = local.clouds.aws.location.regions[var.config.region]
  network                = local.clouds.aws.network
  subnets                = { private = var.networks.aws.subnet_id, public = var.networks.aws.public_subnet_id }
  private_route_table_id = var.networks.aws.private_route_table_id
  firewall               = concat(var.firewall.aws[each.value.bastion ? "bastion" : "vm"], each.value.kubernetes != null ? var.firewall.aws.k3s : [])
  secret_ids             = { for secret in each.value.secrets : secret => var.secrets.aws[secret] }
  peer_cidrs             = local.peers.aws
  ssh_key                = local.ssh_key
}

module "azure" {
  source   = "./azure"
  for_each = { for key, vm in local.vms : vm.name => vm if vm.cloud == "azure" }

  config         = var.config
  name           = each.key
  vm             = each.value
  zone           = local.clouds.azure.location.zones[var.config.zone]
  network        = local.clouds.azure.network
  subnets        = { private = var.networks.azure.subnet_id, public = var.networks.azure.public_subnet_id }
  route_table    = var.networks.azure.route_table
  resource_group = var.networks.azure.resource_group
  location       = var.networks.azure.location
  secret_ids     = { for secret in each.value.secrets : secret => var.secrets.azure[secret] }
  peer_cidrs     = local.peers.azure
  ssh_key        = local.ssh_key
}
