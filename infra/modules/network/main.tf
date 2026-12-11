locals {
  clouds = distinct(concat([var.config.default_cloud], [for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud)]))
  aws    = var.config.clouds.aws
}

module "gcp" {
  source = "./gcp"
  count  = contains(local.clouds, "gcp") ? 1 : 0

  config      = var.config
  region      = var.config.clouds.gcp.location.regions[var.config.region]
  subnet_cidr = var.config.clouds.gcp.network.subnet_cidr
}

module "aws" {
  source = "./aws"
  count  = contains(local.clouds, "aws") ? 1 : 0

  config        = var.config
  network       = local.aws.network
  zone          = local.aws.location.zones[var.config.zone]
  database_zone = [for word, zone in local.aws.location.zones : zone if word != var.config.zone][0]
  account_id    = var.aws_account_id
}

module "azure" {
  source = "./azure"
  count  = contains(local.clouds, "azure") ? 1 : 0

  config          = var.config
  network         = var.config.clouds.azure.network
  location        = var.config.clouds.azure.location.regions[var.config.region]
  subscription_id = var.azure_subscription_id
}
