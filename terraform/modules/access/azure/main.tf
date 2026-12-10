# Permission words -> Azure roles for each VM's managed identity. The VM's own
# service secret lives in the shared vault, so read access is vault-wide.
resource "azurerm_role_assignment" "secrets" {
  for_each             = var.secret_readers
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.principal_ids[each.key]
}

resource "azurerm_role_assignment" "images" {
  for_each             = var.image_readers
  scope                = var.registry_id
  role_definition_name = "AcrPull"
  principal_id         = var.principal_ids[each.key]
}
