locals {
  postgres_vm = var.config.database.type == "vm" ? var.config.database.vm : ""

  clouds          = distinct(concat([var.config.default_cloud], [for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud)]))
  bastion_secrets = ["ssh-host-key", "tailscale-auth-key"]

  readers = concat(
    [
      for name, vm in var.config.vms.instances : {
        name    = name
        cloud   = coalesce(vm.cloud, var.config.default_cloud)
        secrets = distinct(concat(vm.secrets, name == local.postgres_vm ? ["db-password"] : []))
      }
    ],
    [for cloud in local.clouds : { name = "bastion", cloud = cloud, secrets = local.bastion_secrets }],
    [{ name = "database", cloud = var.config.default_cloud, secrets = ["db-password"] }],
  )

  by_cloud = {
    for cloud in local.clouds :
    cloud => sort(distinct(flatten([for reader in local.readers : reader.secrets if reader.cloud == cloud])))
  }
}

ephemeral "random_password" "db" {
  length  = 32
  special = false
}

module "gcp" {
  source = "./gcp"
  count  = length(lookup(local.by_cloud, "gcp", [])) > 0 ? 1 : 0

  config              = var.config
  secrets             = local.by_cloud.gcp
  db_password         = ephemeral.random_password.db.result
  db_password_version = var.config.database.password_version
}

module "aws" {
  source = "./aws"
  count  = length(lookup(local.by_cloud, "aws", [])) > 0 ? 1 : 0

  config              = var.config
  secrets             = local.by_cloud.aws
  db_password         = ephemeral.random_password.db.result
  db_password_version = var.config.database.password_version
}

module "azure" {
  source = "./azure"
  count  = length(lookup(local.by_cloud, "azure", [])) > 0 ? 1 : 0

  config              = var.config
  secrets             = local.by_cloud.azure
  db_password         = ephemeral.random_password.db.result
  db_password_version = var.config.database.password_version
  resource_group      = var.networks.azure.resource_group
  location            = var.networks.azure.location
}
