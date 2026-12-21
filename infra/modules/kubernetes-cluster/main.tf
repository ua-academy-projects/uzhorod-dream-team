# The managed cluster (kubernetes.engine = managed) in the cloud of kubernetes.cloud.
module "gcp" {
  source      = "./gcp"
  count       = var.gcp == null ? 0 : 1
  cluster     = var.gcp.cluster
  project_id  = var.gcp.project_id
  zone        = var.gcp.zone
  network_id  = var.gcp.network_id
  subnet_id   = var.gcp.subnet_id
  subnet_cidr = var.gcp.subnet_cidr
  range_names = var.gcp.range_names
  repository  = var.gcp.repository
  secret_ids  = var.gcp.secret_ids
}

module "azure" {
  source              = "./azure"
  count               = var.azure == null ? 0 : 1
  cluster             = var.azure.cluster
  location            = var.azure.location
  resource_group_name = var.azure.resource_group_name
  subnet_id           = var.azure.subnet_id
  registry_id         = var.azure.registry_id
}

module "aws" {
  source     = "./aws"
  count      = var.aws == null ? 0 : 1
  cluster    = var.aws.cluster
  subnet_ids = var.aws.subnet_ids
  bastion    = var.aws.bastion
}
