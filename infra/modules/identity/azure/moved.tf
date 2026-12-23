moved {
  from = azurerm_user_assigned_identity.this
  to   = azurerm_user_assigned_identity.node
}

moved {
  from = azurerm_key_vault.this
  to   = azurerm_key_vault.secrets
}
