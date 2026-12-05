module "gcp" {
  source = "./gcp"
  count  = length(var.topology.vm_names.gcp) > 0 ? 1 : 0

  cfg      = var.cfg
  vm_names = var.topology.vm_names.gcp
}

module "aws" {
  source = "./aws"
  count  = length(var.topology.vm_names.aws) > 0 ? 1 : 0

  cfg      = var.cfg
  vm_names = var.topology.vm_names.aws
}
