module "alerts" {
  source = "./modules/alerts"

  config = var.config
}

module "dashboard" {
  source = "./modules/dashboard"

  config       = var.config
  filters      = module.alerts.filters
  policy_names = module.alerts.policy_names
}
