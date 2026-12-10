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
  size              = var.aws.size
  allocated_storage = var.aws.allocated_storage
  port              = var.aws.port
}

module "azure" {
  source              = "./azure"
  count               = var.azure == null ? 0 : 1
  name                = var.azure.name
  suffix              = var.azure.suffix
  location            = var.azure.location
  resource_group_name = var.azure.resource_group_name
  vnet_id             = var.azure.vnet_id
  vnet_name           = var.azure.vnet_name
  region              = var.azure.region
  cidr                = var.azure.cidr
  database_name       = var.azure.database_name
  size                = var.azure.size
  postgres_version    = var.azure.postgres_version
  storage_gb          = var.azure.storage_gb
  zone                = var.azure.zone
  key_vault_id        = var.azure.key_vault_id
  key_vault_writer    = var.azure.key_vault_writer
}
