output "public_ips" {
  description = "Public IP addresses of instances with public access enabled"
  value = {
    for key, vm in google_compute_instance.instances :
    key => vm.network_interface[0].access_config[0].nat_ip
    if local.instances[key].public_ip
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
  value = { for key, vm in google_compute_instance.instances : key => vm.id }
}

output "numeric_instance_ids" {
  value = { for key, vm in google_compute_instance.instances : key => vm.instance_id }
}

output "data_disk_ids" {
  value = { for key, disk in google_compute_disk.data : key => disk.id }
}
