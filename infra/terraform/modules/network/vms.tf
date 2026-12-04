locals {
  clouds   = ["gcp", "aws"]
  defaults = var.cfg.vm.defaults

  vms = {
    for cloud in local.clouds : cloud => {
      for name, vm in var.cfg.vm.instances : name => {
        subnet     = coalesce(try(vm.subnet, null), try(local.defaults[cloud].subnet, null), local.defaults.subnet)
        public_ip  = coalesce(try(vm.public_ip, null), try(local.defaults[cloud].public_ip, null), try(local.defaults.public_ip, null), "none")
        private_ip = vm.private_ip
        groups     = vm.groups
      }
      if contains(var.topology.vm_names[cloud], name)
    }
  }

  bastions = {
    for cloud in local.clouds : cloud => {
      subnet = coalesce(try(var.cfg.bastion.subnet, null), try(local.defaults[cloud].subnet, null), local.defaults.subnet)
    }
  }
}
