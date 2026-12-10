module "gcp" {
  source       = "./gcp"
  count        = var.gcp == null ? 0 : 1
  project_id   = var.gcp.project_id
  zone         = var.gcp.zone
  bastion_name = var.gcp.bastion_name
  ssh_port     = var.gcp.ssh_port
  members      = var.gcp.members
}

module "aws" {
  source          = "./aws"
  count           = var.aws == null ? 0 : 1
  name            = var.aws.name
  services        = var.aws.services
  secret_arns     = var.aws.secret_arns
  repository_arns = var.aws.repository_arns
}
