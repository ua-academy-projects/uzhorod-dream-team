module "gcp" {
  source = "./gcp"
  count  = var.vm_monitoring || try(var.cluster.cloud, "") == "gcp" || try(var.config.app.POSTGRES_BACKEND, "") == "cloudsql" ? 1 : 0

  config        = var.config
  vm_monitoring = var.vm_monitoring
  cluster       = try(var.cluster.cloud, "") == "gcp" ? var.cluster : null
}

module "azure" {
  source = "./azure"
  count  = try(var.cluster.cloud, "") == "azure" ? 1 : 0

  config  = var.config
  cluster = var.cluster
}

module "aws" {
  source = "./aws"
  count  = try(var.cluster.cloud, "") == "aws" ? 1 : 0

  config  = var.config
  cluster = var.cluster
}
