locals {
  mappings = var.cfg.mappings.aws
  region   = local.mappings.regions[var.cfg.region]
  zone     = local.mappings.zones[var.cfg.zone]
}
