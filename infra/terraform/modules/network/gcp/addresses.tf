locals {
  defaults       = var.cfg.vm.defaults
  gcp_defaults   = var.cfg.vm.defaults.gcp
  bastion_subnet = coalesce(var.cfg.bastion.subnet, local.gcp_defaults.subnet, local.defaults.subnet)
  vms = {
    for name, vm in var.cfg.vm.instances : name => {
      subnet     = coalesce(vm.subnet, local.gcp_defaults.subnet, local.defaults.subnet)
      public_ip  = coalesce(vm.public_ip, local.gcp_defaults.public_ip, local.defaults.public_ip)
      private_ip = vm.private_ip
      groups     = vm.groups
    } if coalesce(vm.provider, var.cfg.provider) == "gcp"
  }
}

resource "google_compute_address" "private" {
  for_each = local.vms

  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.name_prefix}-${each.key}-private"
  region       = local.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.subnets[each.value.subnet].id
  address      = each.value.private_ip
}

resource "google_compute_address" "public" {
  for_each = { for name, vm in local.vms : name => vm if vm.public_ip == "static" }

  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.name_prefix}-${each.key}-public"
  region       = local.region
  address_type = "EXTERNAL"
  network_tier = var.cfg.gcp.network_tier
}

resource "google_compute_address" "bastion_private" {
  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.name_prefix}-bastion-private"
  region       = local.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.subnets[local.bastion_subnet].id
}
