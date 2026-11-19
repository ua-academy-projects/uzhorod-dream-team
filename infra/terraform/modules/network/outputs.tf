output "network_id" {
  value = one(module.gcp[*].network_id)
}

output "subnetwork_id" {
  value = one(module.gcp[*].subnetwork_id)
}

output "public_ips" {
  value = one(module.gcp[*].public_ips)
}
