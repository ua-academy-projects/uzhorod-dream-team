locals {
  mappings      = var.cfg.mappings.gcp
  location      = local.mappings.regions[var.cfg.region]
  region        = local.location.name
  zone          = local.location.zones[var.cfg.zone]
  instance_name = "${var.cfg.name_prefix}-postgres"
}
