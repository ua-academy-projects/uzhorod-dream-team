module "gcp" {
  source                 = "./gcp"
  count                  = var.gcp == null ? 0 : 1
  config                 = var.gcp.config
  service_account_emails = var.gcp.service_account_emails
  services               = var.gcp.services
  publishers             = var.gcp.publishers
}

module "aws" {
  source   = "./aws"
  count    = var.aws == null ? 0 : 1
  name     = var.aws.name
  services = var.aws.services
}
