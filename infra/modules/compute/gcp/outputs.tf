output "public_ips" {
  description = "Public IP addresses of instances with public access enabled"
  value = {
    for key, vm in google_compute_instance.instances :
    key => vm.network_interface[0].access_config[0].nat_ip
    # try: a VM leaving the config is still in state until it is destroyed (refresh, plan).
    if try(local.instances[key].public_ip, false)
  }
}

output "private_ips" {
  description = "Internal IPv4 addresses keyed by VM resource key."
  value       = { for key, vm in google_compute_instance.instances : key => vm.network_interface[0].network_ip }
}

output "private_dns_names" {
  description = "GCE internal DNS names keyed by VM resource key."
  value       = { for key, vm in google_compute_instance.instances : key => "${vm.name}.${vm.zone}.c.${var.config.project_id}.internal" }
}

output "instance_ids" {
  description = "Terraform IDs of GCE instances keyed by VM resource key."
  value       = { for key, vm in google_compute_instance.instances : key => vm.id }
}

output "numeric_instance_ids" {
  description = "Numeric GCE instance IDs keyed by VM resource key, as used by Cloud Monitoring."
  value       = { for key, vm in google_compute_instance.instances : key => vm.instance_id }
}

output "data_disk_ids" {
  description = "Persistent data disk IDs keyed by \"<vm>/<disk>\"."
  value       = { for key, disk in google_compute_disk.data : key => disk.id }
}
output "bastion_private_ip" {
  description = "Private IPv4 address of the GCP bastion/router, or null when it is not created."
  value       = try(google_compute_instance.bastion[0].network_interface[0].network_ip, null)
}

output "instance_links" {
  description = "Self link, zone and private IP of each VM, keyed by VM resource key; used to build load balancer backends."
  value = { for key, vm in google_compute_instance.instances : key => {
    self_link  = vm.self_link
    zone       = vm.zone
    network_ip = vm.network_interface[0].network_ip
  } }
}

output "bastion_name" {
  description = "Name of the GCP bastion VM, or null when it is not created."
  value       = try(google_compute_instance.bastion[0].name, null)
}
