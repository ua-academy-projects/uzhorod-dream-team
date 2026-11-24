module "gcp" {
  count                  = var.gcp_config == null ? 0 : 1
  source                 = "./gcp"
  config                 = var.gcp_config
  subnet_id              = var.gcp_subnet_id
  service_account_emails = var.gcp_service_accounts
}

module "aws" {
  count              = length(var.aws_instances) > 0 ? 1 : 0
  source             = "./aws"
  name               = var.aws_config.name
  region             = var.aws_config.region
  instances          = var.aws_instances
  subnet_ids         = var.aws_subnet_ids
  security_group_ids = var.aws_security_group_ids
  profiles           = var.aws_profiles
}
