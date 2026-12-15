output "instances" {
  description = "name => { role, zone, self_link (GCP self link, AWS instance id, Azure VM id), private_ip, public_ip }"
  value       = merge(concat([{}], module.gcp[*].instances, module.aws[*].instances, module.azure[*].instances)...)
}
