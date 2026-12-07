output "access" {
  value = {
    gcp = {
      user       = var.ssh_user
      public_key = chomp(file(pathexpand(var.public_key_path)))
    }
  }
}

output "service_accounts" {
  value = { for name, sa in google_service_account.vm : name => sa.email }
}
