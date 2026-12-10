output "gcp_service_account_emails" {
  description = "GCP: service account email per service, or empty."
  value       = try(module.gcp[0].service_account_emails, {})
}

output "gcp_env_secret_ids" {
  description = "GCP: Secret Manager secret ID per service, or empty."
  value       = try(module.gcp[0].env_secret_ids, {})
}

output "aws_arns" {
  description = "AWS: secret ARN per service, or empty."
  value       = try(module.aws[0].arns, {})
}
