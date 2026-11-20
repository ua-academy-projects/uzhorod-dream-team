locals {
  deploy_db_vm = !(var.cfg.modes.managed_sql && var.cfg.modes.postgres_only)
  defaults     = var.cfg.vm.defaults
  gcp_defaults = var.cfg.vm.defaults.gcp

  vms = {
    for name, vm in var.cfg.vm.instances : name => {
      size       = coalesce(vm.size, local.gcp_defaults.size, local.defaults.size)
      subnet     = coalesce(vm.subnet, local.gcp_defaults.subnet, local.defaults.subnet)
      public_ip  = coalesce(vm.public_ip, local.gcp_defaults.public_ip, local.defaults.public_ip)
      private_ip = vm.private_ip
      groups     = vm.groups
      data_disk  = vm.data_disk
      boot_disk = {
        image   = coalesce(vm.boot_disk.image, local.gcp_defaults.boot_disk.image, local.defaults.boot_disk.image)
        size_gb = coalesce(vm.boot_disk.size_gb, local.gcp_defaults.boot_disk.size_gb, local.defaults.boot_disk.size_gb)
        type    = coalesce(vm.boot_disk.type, local.gcp_defaults.boot_disk.type, local.defaults.boot_disk.type)
      }
    }
    if coalesce(vm.provider, var.cfg.provider) == "gcp" && (name != "db" || local.deploy_db_vm)
  }
}
