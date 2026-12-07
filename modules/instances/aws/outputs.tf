output "instances" {
  value = {
    for name, vm in aws_instance.this : name => {
      role       = local.instances[name].role
      zone       = local.instances[name].zone
      self_link  = vm.id
      private_ip = vm.private_ip
      public_ip  = coalesce(vm.public_ip, "")
    }
  }
}
