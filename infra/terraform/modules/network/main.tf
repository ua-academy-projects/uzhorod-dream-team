locals {
  vm_groups = distinct(flatten([for vm in values(var.cfg.vm.instances) : vm.groups]))
  group_ranges = merge(
    { for group in local.vm_groups : group => sort([for vm in values(var.cfg.vm.instances) : "${vm.private_ip}/32" if contains(vm.groups, group)]) },
    { cloudflare = sort(data.cloudflare_ip_ranges.proxy.ipv4_cidrs) },
  )
  active_clouds = var.topology.active_clouds
  tailnet_cidr  = try(var.cfg.tailscale.cidr, "100.64.0.0/10")
  remote_cidrs = {
    for cloud in local.active_clouds : cloud => merge(
      { tailnet = local.tailnet_cidr },
      [
        for other in local.active_clouds : {
          for name, subnet in var.cfg.network.subnets[other] : "${other}-${name}" => subnet.cidr
        } if other != cloud
      ]...
    )
  }
}

data "cloudflare_ip_ranges" "proxy" {}

module "gcp" {
  source = "./gcp"
  count  = contains(local.active_clouds, "gcp") ? 1 : 0

  cfg          = var.cfg
  vms          = local.vms.gcp
  bastion      = local.bastions.gcp
  group_ranges = local.group_ranges
  remote_cidrs = local.remote_cidrs.gcp
}

module "aws" {
  source = "./aws"
  count  = contains(local.active_clouds, "aws") ? 1 : 0

  cfg          = var.cfg
  vms          = local.vms.aws
  bastion      = local.bastions.aws
  group_ranges = local.group_ranges
  remote_cidrs = local.remote_cidrs.aws
}
