output "network_id" {
  value = one(module.gcp[*].network_id)
}

output "subnetwork_ids" {
  value = one(module.gcp[*].subnetwork_ids)
}

output "public_ips" {
  value = one(module.gcp[*].public_ips)
}
