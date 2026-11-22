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
