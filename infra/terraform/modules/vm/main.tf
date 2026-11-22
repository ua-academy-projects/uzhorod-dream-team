module "vm_config" {
  source = "../vm-config"

  cfg = var.cfg
}

module "gcp" {
  source = "./gcp"
  count  = contains(module.vm_config.active_clouds, "gcp") ? 1 : 0

  cfg              = var.cfg
  vms              = module.vm_config.vms.gcp
  bastion          = module.vm_config.bastions.gcp
  service_accounts = var.identities.gcp
  network          = var.network.gcp
}
