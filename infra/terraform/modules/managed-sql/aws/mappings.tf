locals {
  mappings      = var.cfg.mappings.aws
  zone          = local.mappings.regions[var.cfg.region].zones[var.cfg.zone]
  instance_name = "${var.cfg.name_prefix}-postgres"
}
