output "ids" {
  value = {
    for k, i in azurerm_user_assigned_identity.node : k => {
      cloud        = "azure"
      id           = i.id
      principal_id = i.principal_id
      client_id    = i.client_id
    }
  }
}

output "vault_name" {
  value = one(azurerm_key_vault.secrets[*].name)
}
