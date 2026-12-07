module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name       = var.name
  instances  = var.instances
  subnet_ids = var.networks.gcp != null ? var.networks.gcp.subnet_ids : {}
  access     = var.access

  service_accounts = var.service_accounts
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name            = var.name
  instances       = var.instances
  subnet_ids      = var.networks.aws != null ? var.networks.aws.subnet_ids : {}
  security_groups = var.security_groups
  access          = var.access

  instance_profiles = var.instance_profiles
}
