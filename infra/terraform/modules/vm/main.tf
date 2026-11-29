module "topology" {
  source = "../topology"

  cfg = var.cfg
}

module "gcp" {
  source = "./gcp"
  count  = contains(module.topology.active_clouds, "gcp") ? 1 : 0

  cfg                = var.cfg
  vms                = module.topology.vms.gcp
  bastion            = module.topology.bastions.gcp
  service_accounts   = var.identities.gcp
  network            = var.network.gcp
  tailscale_auth_key = var.tailscale.auth_keys.gcp
}

module "aws" {
  source = "./aws"
  count  = contains(module.topology.active_clouds, "aws") ? 1 : 0

  cfg                = var.cfg
  vms                = module.topology.vms.aws
  bastion            = module.topology.bastions.aws
  identities         = var.identities.aws
  network            = var.network.aws
  tailscale_auth_key = var.tailscale.auth_keys.aws
}
