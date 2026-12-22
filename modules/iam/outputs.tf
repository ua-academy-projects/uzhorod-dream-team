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

output "cluster_identity" {
  description = "Azure: { id, tenant_id } of the identity of the managed cluster, ready to use: its roles are granted (null without AKS)"
  value       = one(module.azure[*].cluster_identity)
}

output "eks_roles" {
  description = "AWS: { cluster, node, ebs_csi, lbc } => role ARN of EKS, ready to use: the policies are attached (null without EKS)"
  value       = one(module.aws[*].eks_roles)
}
