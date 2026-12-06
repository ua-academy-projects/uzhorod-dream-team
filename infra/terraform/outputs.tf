output "vms" {
  value = {
    for role, vm in module.vm.instances : role => {
      name         = vm.name
      zone         = vm.zone
      private_ip   = vm.private_ip
      public_ip    = vm.public_ip
      data_disk_id = vm.data_disk_id
    }
  }
}

output "managed_sql" {
  value = one(module.managed_sql)
}

output "bastions" {
  value = module.vm.bastions
}

output "load_balancers" {
  value = module.load_balancer.ips
}
