module "gcp" {
  source = "./gcp"
  count  = var.cfg.provider == "gcp" ? 1 : 0

  cfg         = var.cfg
  alert_email = var.alert_email
  identities  = var.identities.gcp
}
