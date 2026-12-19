# The managed cluster (config.json kubernetes.engine = managed), in the cloud of the cluster: clouds holds that one only, or
# nothing for k3s. Every submodule has the same output `cluster`; the clouds that may be used are checked in outputs.tf of the
# root. EKS: not yet.
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name                = var.name
  project_id          = var.project_id
  region              = var.gcp_region
  network             = var.networks.gcp
  authorized_cidrs    = var.authorized_cidrs
  maintenance_window  = var.settings.maintenance_window
  deletion_protection = var.settings.deletion_protection
  node_pools          = var.node_pools
  node_tags           = var.node_tags
  secure_boot         = var.secure_boot
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  name                = var.name
  region              = var.networks.azure.region
  resource_group_name = var.networks.azure.resource_group_name
  subnet_id           = var.azure.subnet_id
  node_asg_ids        = var.azure.node_asg_ids
  identity            = var.azure.identity
  ingress             = var.networks.azure.ingress
  pod_cidr            = var.pod_cidr
  service_cidr        = var.service_cidr
  maintenance_window  = var.settings.maintenance_window
  deletion_protection = var.settings.deletion_protection
  node_pools          = var.node_pools
  secure_boot         = var.secure_boot
}
