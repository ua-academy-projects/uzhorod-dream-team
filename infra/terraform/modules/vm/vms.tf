locals {
  clouds   = ["gcp", "aws"]
  defaults = var.cfg.vm.defaults

  vms = {
    for cloud in local.clouds : cloud => {
      for name, vm in var.cfg.vm.instances : name => {
        size       = coalesce(try(vm.size, null), try(local.defaults[cloud].size, null), local.defaults.size)
        subnet_id  = var.network[cloud].vms[name].subnet_id
        public_ip  = var.network[cloud].vms[name].public_ip
        private_ip = vm.private_ip
        groups     = vm.groups
        data_disk  = try(vm.data_disk, null)
        boot_disk = {
          image   = coalesce(try(vm.boot_disk.image, null), try(local.defaults[cloud].boot_disk.image, null), local.defaults.boot_disk.image)
          size_gb = coalesce(try(vm.boot_disk.size_gb, null), try(local.defaults[cloud].boot_disk.size_gb, null), local.defaults.boot_disk.size_gb)
          type    = coalesce(try(vm.boot_disk.type, null), try(local.defaults[cloud].boot_disk.type, null), local.defaults.boot_disk.type)
        }
      }
      if contains(keys(try(var.network[cloud].vms, {})), name)
    }
  }

  bastions = {
    for cloud in local.clouds : cloud => {
      size = coalesce(try(var.cfg.bastion.size, null), try(local.defaults[cloud].size, null), local.defaults.size)
      boot_disk = {
        image   = coalesce(try(var.cfg.bastion.boot_disk.image, null), try(local.defaults[cloud].boot_disk.image, null), local.defaults.boot_disk.image)
        size_gb = coalesce(try(var.cfg.bastion.boot_disk.size_gb, null), try(local.defaults[cloud].boot_disk.size_gb, null), local.defaults.boot_disk.size_gb)
        type    = coalesce(try(var.cfg.bastion.boot_disk.type, null), try(local.defaults[cloud].boot_disk.type, null), local.defaults.boot_disk.type)
      }
    }
  }
}
