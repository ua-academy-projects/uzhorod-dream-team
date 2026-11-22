locals {
  vm_groups = distinct(flatten([for vm in values(var.cfg.vm.instances) : vm.groups]))
  group_ranges = merge(
    { for group in local.vm_groups : group => sort([for vm in values(var.cfg.vm.instances) : "${vm.private_ip}/32" if contains(vm.groups, group)]) },
    { cloudflare = sort(data.cloudflare_ip_ranges.proxy.ipv4_cidrs) },
  )
  active_clouds = distinct(concat([var.cfg.provider], [for vm in values(var.cfg.vm.instances) : coalesce(lookup(vm, "provider", null), var.cfg.provider)]))
  gcp_remote_cidrs = flatten([
    for cloud in local.active_clouds : [for subnet in values(var.cfg.network.subnets[cloud]) : subnet.cidr] if cloud != "gcp"
  ])
}

data "cloudflare_ip_ranges" "proxy" {}

module "gcp" {
  source = "./gcp"
  count  = contains(local.active_clouds, "gcp") ? 1 : 0

  cfg          = var.cfg
  group_ranges = local.group_ranges
  remote_cidrs = local.gcp_remote_cidrs
}

module "aws" {
  source = "./aws"
  count  = contains(local.active_clouds, "aws") ? 1 : 0

  cfg          = var.cfg
  group_ranges = local.group_ranges
}
