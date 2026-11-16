locals {
  cfg = jsondecode(file(var.config_path))
}

module "network" {
  source = "./modules/network/"

  cfg      = local.cfg
  admin_ip = var.admin_ip
}

module "registry" {
  source = "./modules/registry/"

  cfg     = local.cfg
  readers = google_service_account.vm
}

module "secrets" {
  source = "./modules/secrets/"

  cfg              = local.cfg
  service_accounts = google_service_account.vm
  revisions        = var.secret_revisions
  payloads         = var.secret_payloads
}

module "managed_sql" {
  source = "./modules/managed-sql"
  count  = local.cfg.modes.managed_sql ? 1 : 0

  cfg              = local.cfg
  network          = module.network
  service_accounts = google_service_account.vm
  secrets          = module.secrets
  revisions        = var.secret_revisions
}

module "vm" {
  source = "./modules/vm"

  cfg              = local.cfg
  service_accounts = google_service_account.vm
  network          = module.network
}

module "monitoring" {
  source = "./modules/monitoring"
  count  = contains(keys(local.cfg), "monitoring") && try(local.cfg.monitoring.enabled, true) ? 1 : 0

  cfg         = local.cfg
  alert_email = var.alert_email
}

moved {
  from = module.cloud_sql
  to   = module.managed_sql
}
