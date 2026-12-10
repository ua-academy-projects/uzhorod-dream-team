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

output "azure_vault_id" {
  description = "Azure Key Vault ID, or null."
  value       = try(module.azure[0].vault_id, null)
}
output "azure_vault_uri" {
  description = "Azure Key Vault URI, or null."
  value       = try(module.azure[0].vault_uri, null)
}
output "azure_operator_access_id" {
  description = "Operator write access to the vault (ordering for secret writes)."
  value       = try(module.azure[0].operator_access_id, null)
}
