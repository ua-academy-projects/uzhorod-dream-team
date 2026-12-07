output "bastions" {
  description = "Name => { cloud, public_ip, private_ip }"
  value = {
    for name, vm in module.instance.instances : name => {
      cloud      = var.bastions[name].cloud
      public_ip  = vm.public_ip
      private_ip = vm.private_ip
    }
  }
}
