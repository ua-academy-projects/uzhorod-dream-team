locals {
  tags = { app = var.config.prefix, managed-by = "terraform" }
}

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "vault" {
  name                       = "${var.config.prefix}-kv"
  resource_group_name        = var.resource_group
  location                   = var.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  tags                       = local.tags
}

resource "azurerm_role_assignment" "terraform" {
  scope                = azurerm_key_vault.vault.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_key_vault_secret" "secret" {
  for_each         = toset(var.secrets)
  name             = "${var.config.prefix}-${each.key}"
  key_vault_id     = azurerm_key_vault.vault.id
  value_wo         = each.key == "db-password" ? var.db_password : "unset"
  value_wo_version = each.key == "db-password" ? var.db_password_version : 1
  tags             = local.tags

  depends_on = [azurerm_role_assignment.terraform]
}
