locals {
  mappings      = var.cfg.mappings.gcp
  region        = local.mappings.regions[var.cfg.region]
  zone          = local.mappings.zones[var.cfg.zone]
  instance_name = "${var.cfg.name_prefix}-postgres"
}
