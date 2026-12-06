module "gcp" {
  source = "./gcp"
  count  = length(try(var.cfg.load_balancers, {})) > 0 ? 1 : 0

  cfg     = var.cfg
  vms     = { for name in var.topology.vm_names.gcp : name => merge(var.vms[name], { groups = var.cfg.vm.instances[name].groups }) }
  network = var.network.gcp
}
