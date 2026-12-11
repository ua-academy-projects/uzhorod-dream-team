output "ids" {
  description = "secret (its config.json name) => its id in Azure, for the VM's access to it"
  value       = { for name, secret in azurerm_key_vault_secret.secret : name => secret.resource_versionless_id }
}
