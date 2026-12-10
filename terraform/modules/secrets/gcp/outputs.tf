output "service_account_emails" {
  description = "Per-service VM service account emails keyed by service."
  value       = { for key, account in google_service_account.service : key => account.email }
}

output "env_secret_ids" {
  description = "Secret Manager secret IDs with each service environment, keyed by service."
  value       = { for key, secret in google_secret_manager_secret.service_env : key => secret.secret_id }
}
