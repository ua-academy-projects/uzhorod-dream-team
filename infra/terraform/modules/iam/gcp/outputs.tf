output "identities" {
  value = { for name, account in google_service_account.vm : name => { email = account.email } }
}
