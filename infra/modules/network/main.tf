module "gcp" {
  source = "./gcp"
  count  = var.gcp_config == null ? 0 : 1
  config = var.gcp_config
}

module "aws" {
  source          = "./aws"
  count           = var.aws_config == null ? 0 : 1
  name            = var.aws_config.network.name
  vpc_cidr        = var.aws_config.network.cidr
  public_subnets  = var.aws_config.network.public_subnets
  private_subnets = var.aws_config.network.private_subnets
  nat_subnet      = var.aws_config.network.nat_subnet
}

module "azure" {
  source     = "./azure"
  count      = var.azure == null ? 0 : 1
  name       = var.azure.name
  region     = var.azure.region
  cidr       = var.azure.network.cidr
  vm_subnet  = var.azure.network.vm_subnet
  aks_subnet = var.azure.aks_subnet
}
