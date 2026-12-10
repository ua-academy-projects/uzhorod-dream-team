module "gcp" {
  source                 = "./gcp"
  count                  = var.gcp == null ? 0 : 1
  config                 = var.gcp.config
  monitoring             = var.gcp.monitoring
  instance_ids           = var.gcp.instance_ids
  service_account_emails = var.gcp.service_account_emails
  public_ips             = var.gcp.public_ips
  uptime_host            = var.gcp.uptime_host
}

module "aws" {
  source        = "./aws"
  count         = var.aws == null ? 0 : 1
  name          = var.aws.name
  instance_ids  = var.aws.instance_ids
  email         = var.aws.email
  cpu_threshold = var.aws.cpu_threshold
}
