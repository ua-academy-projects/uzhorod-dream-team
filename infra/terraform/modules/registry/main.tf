locals {
  vm_images = {
    for cloud in ["gcp", "aws"] : cloud => {
      for name, vm in var.cfg.vm.instances : name => toset(lookup(vm, "registry_images", []))
      if lookup(vm, "provider", var.cfg.provider) == cloud && length(lookup(vm, "registry_images", [])) > 0
    }
  }
}

module "gcp" {
  source = "./gcp"
  count  = length(local.vm_images.gcp) > 0 ? 1 : 0

  cfg        = var.cfg
  vm_images  = local.vm_images.gcp
  identities = var.identities.gcp
}

module "aws" {
  source = "./aws"
  count  = length(local.vm_images.aws) > 0 ? 1 : 0

  cfg        = var.cfg
  vm_images  = local.vm_images.aws
  identities = var.identities.aws
}
