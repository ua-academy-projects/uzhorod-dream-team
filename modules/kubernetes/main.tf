# The managed cluster (config.json kubernetes.engine = managed), in the cloud of the cluster: clouds holds that one only, or
# nothing for k3s. GCP only for now (checked in outputs.tf of the root): EKS and AKS get a submodule with the same output
# `cluster`.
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
