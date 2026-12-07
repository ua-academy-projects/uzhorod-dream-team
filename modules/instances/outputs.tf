output "instances" {
  description = "name => { role, zone, self_link (GCP self link, AWS instance id), private_ip, public_ip }"
  value       = merge(concat([{}], module.gcp[*].instances, module.aws[*].instances)...)
}
