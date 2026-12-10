output "fqdn" {
  description = "Private host name of the server."
  value       = azurerm_postgresql_flexible_server.main.fqdn
}
output "admin_password_secret" {
  description = "Key Vault secret that holds the admin password."
  value       = azurerm_key_vault_secret.admin_password.name
}
