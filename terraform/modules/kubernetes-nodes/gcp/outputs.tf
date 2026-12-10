output "email" {
  description = "Email of the service account attached to K3s nodes."
  value       = google_service_account.node.email
}

output "token_secret_id" {
  description = "Secret Manager secret ID holding the K3s cluster join token."
  value       = google_secret_manager_secret.cluster_token.secret_id
}
