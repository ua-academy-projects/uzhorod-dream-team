module "gcp" {
  source                 = "./gcp"
  count                  = var.gcp == null ? 0 : 1
  config                 = var.gcp.config
  network_id             = var.gcp.network_id
  service_account_emails = var.gcp.service_account_emails
  client_services        = var.gcp.client_services
}

module "aws" {
  source            = "./aws"
  count             = var.aws == null ? 0 : 1
  name              = var.aws.name
  database_name     = var.aws.database_name
  subnet_ids        = var.aws.subnet_ids
  security_group_id = var.aws.security_group_id
  instance_class    = var.aws.instance_class
  allocated_storage = var.aws.allocated_storage
  port              = var.aws.port
}
