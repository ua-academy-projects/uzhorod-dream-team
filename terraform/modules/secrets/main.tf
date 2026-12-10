# One entry point for every cloud; each child is created only when its input is set.
module "gcp" {
  source = "./gcp"
  count  = var.gcp == null ? 0 : 1
  config = var.gcp.config
}

module "aws" {
  source   = "./aws"
  count    = var.aws == null ? 0 : 1
  name     = var.aws.name
  services = var.aws.services
}
