resource "google_compute_address" "private" {
  for_each = var.vms

  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.name_prefix}-${each.key}-private"
  region       = local.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.subnets[each.value.subnet].id
  address      = each.value.private_ip
}

resource "google_compute_address" "public" {
  for_each = { for name, vm in var.vms : name => vm if vm.public_ip == "static" }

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
  subnetwork   = google_compute_subnetwork.subnets[var.bastion.subnet].id
}
