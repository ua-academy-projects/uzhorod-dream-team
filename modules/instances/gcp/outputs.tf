output "instances" {
  value = {
    for name, vm in google_compute_instance.this : name => {
      role       = local.instances[name].role
      zone       = local.instances[name].zone
      self_link  = vm.self_link
      private_ip = vm.network_interface[0].network_ip
      public_ip  = try(vm.network_interface[0].access_config[0].nat_ip, "")
    }
  }
}
