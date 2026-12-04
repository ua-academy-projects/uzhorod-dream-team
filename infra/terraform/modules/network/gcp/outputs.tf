output "network_id" {
  value = google_compute_network.main.id
}

output "subnet_ids" {
  value = { for name, subnet in google_compute_subnetwork.subnets : name => subnet.id }
}

output "public_ips" {
  value = { for name, address in google_compute_address.public : name => address.address }
}

output "bastion_private_ip" {
  value = google_compute_address.bastion_private.address
}

output "bastion_subnet_id" {
  value = google_compute_subnetwork.subnets[var.bastion.subnet].id
}

output "vms" {
  value = {
    for name, vm in var.vms : name => {
      subnet_id = google_compute_subnetwork.subnets[vm.subnet].id
      public_ip = vm.public_ip
    }
  }
  description = "Placement of this cloud's VMs: subnet ID and public IP mode (none, ephemeral or static)"
}
