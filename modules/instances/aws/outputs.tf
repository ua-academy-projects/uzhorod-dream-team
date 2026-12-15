output "instances" {
  value = {
    for name, vm in aws_instance.vm : name => {
      role       = local.instances[name].role
      zone       = local.instances[name].zone
      self_link  = vm.id
      private_ip = vm.private_ip
      public_ip  = coalesce(vm.public_ip, "")
      nic_id     = vm.primary_network_interface_id # the route to a database in another cloud goes to the bastion's
    }
  }
}
