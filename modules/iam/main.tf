# Identities: the ssh key for the VMs and an identity per VM with its permissions (GCP service account, AWS instance profile).
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name             = var.name
  project_id       = var.project_id
  bucket           = var.bucket
  artifacts_prefix = var.artifacts_prefix
  instances        = var.instances
  roles            = var.roles
  secret_ids       = var.secret_ids
  ssh_user         = var.ssh_user
  public_key_path  = var.public_key_path
}

module "aws" {
  source = "./aws"
  count  = contains(var.clouds, "aws") ? 1 : 0

  name            = var.name
  instances       = var.instances
  roles           = var.roles
  secret_ids      = var.secret_ids
  ssh_user        = var.ssh_user
  public_key_path = var.public_key_path
}
