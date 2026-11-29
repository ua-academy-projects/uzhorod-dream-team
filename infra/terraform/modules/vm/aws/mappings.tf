locals {
  mappings = var.cfg.mappings.aws
  location = local.mappings.regions[var.cfg.region]
  region   = local.location.name
  zone     = local.location.zones[var.cfg.zone]
}
