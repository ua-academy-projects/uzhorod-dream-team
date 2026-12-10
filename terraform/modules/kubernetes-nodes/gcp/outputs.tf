output "email" {
  description = "Email of the service account attached to K3s nodes."
  value       = google_service_account.node.email
}
