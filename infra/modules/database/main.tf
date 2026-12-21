locals {
  cloud   = var.config.default_cloud
  tables  = var.config.clouds[local.cloud]
  managed = var.config.database.type == "managed"

  postgres_vm = var.config.database.vm == "" ? null : var.config.vms.instances[var.config.database.vm]
}

module "gcp" {
  source = "./gcp"
  count  = local.managed && local.cloud == "gcp" ? 1 : 0

  config     = var.config
  network_id = var.networks.gcp.network_id
  region     = local.tables.location.regions[var.config.region]
  zone       = local.tables.location.zones[var.config.zone]
  size       = local.tables.database.sizes[var.config.database.managed.size] # "small" -> "db-f1-micro"
  password   = var.password
}

module "aws" {
  source = "./aws"
  count  = local.managed && local.cloud == "aws" ? 1 : 0

  config = var.config
  network = {
    network_id          = var.networks.aws.network_id
    database_subnet_ids = var.networks.aws.database_subnet_ids
    subnet_cidr         = var.config.clouds.aws.network.subnet_cidr
  }
  zone     = local.tables.location.zones[var.config.zone]
  size     = local.tables.database.sizes[var.config.database.managed.size] # "small" -> "db.t4g.micro"
  password = var.password
}

module "azure" {
  source = "./azure"
  count  = local.managed && local.cloud == "azure" ? 1 : 0

  config         = var.config
  resource_group = var.networks.azure.resource_group
  location       = var.networks.azure.location
  zone           = local.tables.location.zones[var.config.zone]
  network_id     = var.networks.azure.network_id
  subnet_id      = var.networks.azure.database_subnet_id
  size           = local.tables.database.sizes[var.config.database.managed.size]
  password       = var.password
}
