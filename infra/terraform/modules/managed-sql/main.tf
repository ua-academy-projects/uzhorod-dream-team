module "gcp" {
  source = "./gcp"
  count  = var.topology.sql_provider == "gcp" ? 1 : 0

  cfg              = var.cfg
  network          = var.network.gcp
  secrets          = var.secrets.gcp
  service_accounts = var.identities.gcp
  revisions        = var.revisions
}

module "aws" {
  source = "./aws"
  count  = var.topology.sql_provider == "aws" ? 1 : 0

  cfg       = var.cfg
  network   = var.network.aws
  secrets   = var.secrets.aws
  revisions = var.revisions
}
