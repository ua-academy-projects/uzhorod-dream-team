module "gcp" {
  source = "./gcp"
  count  = contains(var.topology.active_clouds, "gcp") ? 1 : 0

  cfg                = var.cfg
  vms                = local.vms.gcp
  bastion            = local.bastions.gcp
  service_accounts   = var.identities.gcp
  network            = var.network.gcp
  tailscale_auth_key = var.tailscale.auth_keys.gcp
}

module "aws" {
  source = "./aws"
  count  = contains(var.topology.active_clouds, "aws") ? 1 : 0

  cfg                = var.cfg
  vms                = local.vms.aws
  bastion            = local.bastions.aws
  identities         = var.identities.aws
  network            = var.network.aws
  tailscale_auth_key = var.tailscale.auth_keys.aws
}
