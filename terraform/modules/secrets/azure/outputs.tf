output "vault_id" {
  description = "Key Vault resource ID."
  value       = azurerm_key_vault.main.id
}
output "vault_uri" {
  description = "Key Vault URI."
  value       = azurerm_key_vault.main.vault_uri
}
output "operator_access_id" {
  description = "Role assignment that lets the operator write secrets; depend on it before writing."
  value       = azurerm_role_assignment.operator.id
}
