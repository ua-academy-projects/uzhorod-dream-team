locals {
  location = var.cfg.mappings.gcp.regions[var.cfg.region]
  region   = local.location.name
  zone     = local.location.zones[var.cfg.zone]
}
