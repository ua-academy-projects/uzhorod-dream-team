# Identities: the ssh key for the VMs, an identity per VM with its permissions (GCP service account, AWS instance profile). The
# nodes of a managed cluster are not here: modules/kubernetes makes their account.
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
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  ssh_user        = var.ssh_user
  public_key_path = var.public_key_path
}
