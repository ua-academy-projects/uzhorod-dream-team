# A network per cloud in use: GCP from providers.gcp, AWS from providers.aws (config.json)
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name         = var.name
  region       = var.gcp.region
  subnets      = var.gcp.subnets
  pod_cidr     = var.pod_cidr
  service_cidr = var.service_cidr
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name    = var.name
  cidr    = var.aws.cidr
  zones   = values(var.aws.zones)
  subnets = var.aws.subnets
  managed = var.managed_cloud == "aws"
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  name    = var.name
  cidr    = var.azure.cidr
  subnets = var.azure.subnets
  region  = var.azure.region
  managed = var.managed_cloud == "azure"
}
