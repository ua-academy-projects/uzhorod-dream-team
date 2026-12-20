# Managed PostgreSQL in managed_db.cloud (the cluster's by default): Cloud SQL (GCP), RDS (AWS) or Flexible Server (Azure),
# private addresses only. In another cloud than the cluster the nodes reach it through the bastions (routes, firewall).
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

  name                   = var.name
  vpc_id                 = var.networks.aws != null ? var.networks.aws.id : null
  subnet_ids             = var.networks.aws != null ? values(var.networks.aws.subnet_ids["private"]) : []
  client_security_groups = var.client_security_groups
  settings               = var.settings
}

module "azure" {
  source = "./azure"
  count  = var.enabled && var.cloud == "azure" ? 1 : 0

  name                = var.name
  region              = var.networks.azure != null ? var.networks.azure.region : null
  resource_group_name = var.networks.azure != null ? var.networks.azure.resource_group_name : null
  subnet_id           = var.networks.azure != null ? var.networks.azure.subnet_ids["private"] : null
  private_ip          = var.private_ip
  settings            = var.settings
}
