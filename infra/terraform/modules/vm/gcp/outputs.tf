output "instances" {
  value = {
    for name, vm in google_compute_instance.vms : name => {
      name         = vm.name
      instance_id  = vm.instance_id
      self_link    = vm.self_link
      zone         = vm.zone
      private_ip   = vm.network_interface[0].network_ip
      public_ip    = try(vm.network_interface[0].access_config[0].nat_ip, null)
      data_disk_id = try(google_compute_disk.data[name].id, null)
    }
  }
}

output "bastion" {
  value = {
    name       = google_compute_instance.bastion.name
    zone       = google_compute_instance.bastion.zone
    private_ip = google_compute_instance.bastion.network_interface[0].network_ip
    public_ip  = google_compute_instance.bastion.network_interface[0].access_config[0].nat_ip
  }
}
