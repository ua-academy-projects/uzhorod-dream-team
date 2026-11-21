module "gcp" {
  source = "./gcp"
  count  = var.cfg.provider == "gcp" ? 1 : 0

  cfg              = var.cfg
  service_accounts = var.identities.gcp
  payloads         = var.payloads
  revisions        = var.revisions
}
