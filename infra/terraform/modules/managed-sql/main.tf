module "gcp" {
  source = "./gcp"
  count  = var.cfg.provider == "gcp" ? 1 : 0

  cfg              = var.cfg
  network          = var.network
  secrets          = var.secrets
  service_accounts = var.identities.gcp
  revisions        = var.revisions
}
