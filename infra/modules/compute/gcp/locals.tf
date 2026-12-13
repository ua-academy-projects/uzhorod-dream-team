locals {
  # The bastion has its own resource; every other VM arrives resolved by modules/vm-config.
  instances = { for key, vm in var.config.compute.instances : key => vm if key != "bastion" }
  data_disks = merge({}, [for vm_key, vm in local.instances : {
    for disk_key, disk in vm.data_disks : "${vm_key}/${disk_key}" => merge(disk, {
      vm_key = vm_key
      name   = "${vm.name}-${disk_key}"
      zone   = vm.zone
    })
  }]...)
}
