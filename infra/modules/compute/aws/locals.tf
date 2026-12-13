locals {
  data_disks = merge({}, [for vm_key, vm in var.instances : {
    for disk_key, disk in vm.data_disks : "${vm_key}/${disk_key}" => merge(disk, {
      vm_key   = vm_key
      disk_key = disk_key
    })
  }]...)
}
