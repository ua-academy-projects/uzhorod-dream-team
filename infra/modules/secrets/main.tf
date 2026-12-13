# One entry point for every cloud; each child is created only when its input is set.
module "gcp" {
  source = "./gcp"
  count  = var.gcp == null ? 0 : 1
  config = var.gcp.config
}

module "aws" {
  source   = "./aws"
  count    = var.aws == null ? 0 : 1
  name     = var.aws.name
  services = var.aws.services
}

module "azure" {
  source              = "./azure"
  count               = var.azure == null ? 0 : 1
  name                = var.azure.name
  suffix              = var.azure.suffix
  location            = var.azure.location
  resource_group_name = var.azure.resource_group_name
}
