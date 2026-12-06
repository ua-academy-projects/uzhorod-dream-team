locals {
  cfg = jsondecode(file(var.config_path))
}

module "topology" {
  source = "./modules/topology"

  cfg = local.cfg
}

module "iam" {
  source = "./modules/iam"

  topology = module.topology
  cfg      = local.cfg
}

module "network" {
  source = "./modules/network"

  topology = module.topology
  cfg      = local.cfg
}

module "registry" {
  source = "./modules/registry"

  topology     = module.topology
  cfg          = local.cfg
  image_puller = module.iam.image_puller
}

module "secrets" {
  source = "./modules/secrets"

  topology   = module.topology
  cfg        = local.cfg
  revisions  = var.secret_revisions
  payloads   = var.secret_payloads
  principals = module.iam.principals
}

module "tailscale" {
  source = "./modules/tailscale"

  topology = module.topology
  cfg      = local.cfg
}

module "managed_sql" {
  source = "./modules/managed-sql"
  count  = local.cfg.modes.managed_sql ? 1 : 0

  topology  = module.topology
  cfg       = local.cfg
  network   = module.network
  secrets   = module.secrets.secrets
  revisions = var.secret_revisions
}

module "vm" {
  source = "./modules/vm"

  topology   = module.topology
  cfg        = local.cfg
  identities = module.iam.identities
  network    = module.network
  tailscale  = module.tailscale

  depends_on = [module.tailscale]
}

module "load_balancer" {
  source = "./modules/load-balancer"

  topology = module.topology
  cfg      = local.cfg
  network  = module.network
  vms      = module.vm.instances
}

module "monitoring" {
  source = "./modules/monitoring"
  count  = contains(keys(local.cfg), "monitoring") && try(local.cfg.monitoring.enabled, true) ? 1 : 0

  topology    = module.topology
  cfg         = local.cfg
  alert_email = var.alert_email
  identities  = module.iam.identities
}
