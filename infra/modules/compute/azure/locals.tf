locals {
  vms = merge(var.instances, var.bastion == null ? {} : { bastion = merge(var.bastion, { public_ip = true, data_disks = {}, groups = [] }) })
}
