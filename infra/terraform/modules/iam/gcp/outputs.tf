output "identities" {
  value = { for name, account in google_service_account.vm : name => { email = account.email } }
}

output "principals" {
  value       = local.principals
  description = "IAM principal of each service's Kubernetes service account, by service name"
}

output "image_puller" {
  value = { email = google_service_account.image_puller.email }
}
