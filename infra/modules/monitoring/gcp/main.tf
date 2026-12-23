locals {
  cluster_name = try(var.cluster.name, null)
}

module "logging" {
  source = "./modules/logging"
  count  = local.cluster_name != null ? 1 : 0

  cluster_name = local.cluster_name
}

module "alerts" {
  source = "./modules/alerts"

  config        = var.config
  vm_monitoring = var.vm_monitoring
  cluster_name  = local.cluster_name
  promql        = try(module.logging[0].promql, {})

  depends_on = [module.logging]
}

module "dashboard" {
  source = "./modules/dashboard"

  config        = var.config
  vm_monitoring = var.vm_monitoring
  cluster_name  = local.cluster_name
  filters       = module.alerts.filters
  policy_names  = module.alerts.policy_names
}
