locals {
  mappings      = var.cfg.mappings.aws
  zone          = local.mappings.zones[var.cfg.zone]
  instance_name = "${var.cfg.name_prefix}-postgres"
}
