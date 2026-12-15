# The load balancers of the cluster, in the cloud of the cluster (clouds holds that one only)
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name       = var.name
  region     = var.gcp_region
  servers    = var.servers
  subnet_ids = var.networks.gcp != null ? var.networks.gcp.subnet_ids : {}
  internal   = var.internal
  external   = var.external
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name       = var.name
  vpc_id     = var.networks.aws != null ? var.networks.aws.id : null
  subnet_ids = var.networks.aws != null ? var.networks.aws.subnet_ids : {}
  servers    = var.servers
  internal   = var.internal
  external   = var.external
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  name                = var.name
  region              = var.networks.azure != null ? var.networks.azure.region : null
  resource_group_name = var.networks.azure != null ? var.networks.azure.resource_group_name : null
  subnet_ids          = var.networks.azure != null ? var.networks.azure.subnet_ids : {}
  servers             = var.servers
  internal            = var.internal
  external            = var.external
}
