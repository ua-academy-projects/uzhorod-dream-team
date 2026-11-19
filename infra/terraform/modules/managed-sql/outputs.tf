output "connection_name" {
  value = one(module.gcp[*].connection_name)
}

output "dns_name" {
  value = one(module.gcp[*].dns_name)
}

output "endpoint_ip" {
  value = one(module.gcp[*].endpoint_ip)
}
