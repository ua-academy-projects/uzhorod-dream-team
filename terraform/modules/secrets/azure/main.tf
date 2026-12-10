data "azurerm_client_config" "current" {}

# Key Vault names are global: the suffix comes from the subscription, so it is stable.
resource "azurerm_key_vault" "main" {
  name                       = "${var.name}-kv-${var.suffix}"
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  purge_protection_enabled   = false
  soft_delete_retention_days = 7
}

# The operator running Terraform/Ansible writes the secret values (as with the
# GCP secrets, values are not kept in Terraform).
resource "azurerm_role_assignment" "operator" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}
