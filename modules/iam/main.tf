# Identities: the ssh key for the VMs, an identity per VM with its permissions (GCP service account, AWS instance profile). The
# nodes of a managed cluster are not here: modules/kubernetes makes their account (GKE). AKS needs an identity of the cluster
# itself, with its roles in place before the cluster: that one is in ./azure. EKS needs roles of the cluster, its nodes and its
# add-ons before the cluster: those are in ./aws.
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name            = var.name
  project_id      = var.project_id
  instances       = var.instances
  roles           = var.roles
  ssh_user        = var.ssh_user
  public_key_path = var.public_key_path
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name            = var.name
  instances       = var.instances
  roles           = var.roles
  ssh_user        = var.ssh_user
  public_key_path = var.public_key_path
  managed         = var.managed_cloud == "aws"
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  name                = var.name
  region              = var.networks.azure != null ? var.networks.azure.region : null
  resource_group_name = var.networks.azure != null ? var.networks.azure.resource_group_name : null
  resource_group_id   = var.networks.azure != null ? var.networks.azure.resource_group_id : null
  managed             = var.managed_cloud == "azure"

  ssh_user        = var.ssh_user
  public_key_path = var.public_key_path
}
