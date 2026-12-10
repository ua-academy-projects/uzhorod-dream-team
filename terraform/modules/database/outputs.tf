output "gcp_connection_name" {
  description = "GCP: Cloud SQL instance connection name, or null."
  value       = try(module.gcp[0].connection_name, null)
}

output "gcp_private_ip" {
  description = "GCP: Cloud SQL private address, or null."
  value       = try(module.gcp[0].private_ip, null)
}

output "aws_address" {
  description = "AWS: RDS endpoint address, or null."
  value       = try(module.aws[0].address, null)
}

output "aws_master_secret_arn" {
  description = "AWS: ARN of the RDS-managed master password secret, or null."
  value       = try(module.aws[0].master_secret_arn, null)
}
