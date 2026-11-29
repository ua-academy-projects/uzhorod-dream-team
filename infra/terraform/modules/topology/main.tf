locals {
  clouds       = ["gcp", "aws"]
  defaults     = var.cfg.vm.defaults
  deploy_db_vm = !(var.cfg.modes.managed_sql && var.cfg.modes.postgres_only)

  sql_provider = var.cfg.modes.managed_sql ? coalesce(var.cfg.managed_sql.provider, var.cfg.provider) : null
  active_clouds = distinct(compact(concat(
    [var.cfg.provider, local.sql_provider],
    [for vm in values(var.cfg.vm.instances) : coalesce(vm.provider, var.cfg.provider)],
  )))

  vms = {
    for cloud in local.clouds : cloud => {
      for name, vm in var.cfg.vm.instances : name => {
        size       = coalesce(vm.size, local.defaults[cloud].size, local.defaults.size)
        subnet     = coalesce(vm.subnet, local.defaults[cloud].subnet, local.defaults.subnet)
        public_ip  = coalesce(vm.public_ip, local.defaults[cloud].public_ip, local.defaults.public_ip)
        private_ip = vm.private_ip
        groups     = vm.groups
        data_disk  = vm.data_disk
        boot_disk = {
          image   = coalesce(vm.boot_disk.image, local.defaults[cloud].boot_disk.image, local.defaults.boot_disk.image)
          size_gb = coalesce(vm.boot_disk.size_gb, local.defaults[cloud].boot_disk.size_gb, local.defaults.boot_disk.size_gb)
          type    = coalesce(vm.boot_disk.type, local.defaults[cloud].boot_disk.type, local.defaults.boot_disk.type)
        }
      }
      if coalesce(vm.provider, var.cfg.provider) == cloud && (name != "db" || local.deploy_db_vm)
    }
  }

  bastions = {
    for cloud in local.clouds : cloud => {
      size   = coalesce(var.cfg.bastion.size, local.defaults[cloud].size, local.defaults.size)
      subnet = coalesce(var.cfg.bastion.subnet, local.defaults[cloud].subnet, local.defaults.subnet)
      boot_disk = {
        image   = coalesce(var.cfg.bastion.boot_disk.image, local.defaults[cloud].boot_disk.image, local.defaults.boot_disk.image)
        size_gb = coalesce(var.cfg.bastion.boot_disk.size_gb, local.defaults[cloud].boot_disk.size_gb, local.defaults.boot_disk.size_gb)
        type    = coalesce(var.cfg.bastion.boot_disk.type, local.defaults[cloud].boot_disk.type, local.defaults.boot_disk.type)
      }
    }
  }
}
