output "access" {
  description = "Cloud => { user, public_key, key_name (AWS key pair) }"
  value       = merge(concat([{}], module.gcp[*].access, module.aws[*].access, module.azure[*].access)...)
}

output "service_accounts" {
  description = "GCP: VM name => service account email"
  value       = merge(concat([{}], module.gcp[*].service_accounts)...)
}

output "instance_profiles" {
  description = "AWS: VM name => instance profile name"
  value       = merge(concat([{}], module.aws[*].instance_profiles)...)
}
