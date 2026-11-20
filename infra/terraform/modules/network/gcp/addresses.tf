resource "google_compute_address" "private" {
  for_each = var.cfg.vm.instances

  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.network.name}-${each.key}-private"
  region       = local.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.subnets[coalesce(each.value.subnet, var.cfg.vm.defaults.subnet)].id
  address      = each.value.private_ip
}

resource "google_compute_address" "public" {
  for_each = { for name, vm in var.cfg.vm.instances : name => vm if vm.public_ip }

  project      = var.cfg.gcp.project_id
  name         = "${var.cfg.network.name}-${each.key}-public"
  region       = local.region
  address_type = "EXTERNAL"
  network_tier = var.cfg.gcp.network_tier
}
