# Managed PostgreSQL in the cloud of the cluster: Cloud SQL (GCP) or RDS (AWS), private addresses only
module "gcp" {
  source = "./gcp"
  count  = var.enabled && var.cloud == "gcp" ? 1 : 0

  name       = var.name
  region     = var.gcp_region
  network_id = var.networks.gcp != null ? var.networks.gcp.id : null
  settings   = var.settings
}

module "aws" {
  source = "./aws"
  count  = var.enabled && var.cloud == "aws" ? 1 : 0

  name                  = var.name
  vpc_id                = var.networks.aws != null ? var.networks.aws.id : null
  subnet_ids            = var.networks.aws != null ? values(var.networks.aws.subnet_ids["private"]) : []
  client_security_group = var.client_security_group
  settings              = var.settings
}
