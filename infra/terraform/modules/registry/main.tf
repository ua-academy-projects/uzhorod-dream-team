locals {
  images = toset(try(var.cfg.registry.images, []))
}

module "gcp" {
  source = "./gcp"
  count  = length(local.images) > 0 && length(var.topology.vm_names.gcp) > 0 ? 1 : 0

  cfg          = var.cfg
  image_puller = var.image_puller
}

module "aws" {
  source = "./aws"
  count  = length(local.images) > 0 && length(var.topology.vm_names.aws) > 0 ? 1 : 0

  cfg    = var.cfg
  images = local.images
}
