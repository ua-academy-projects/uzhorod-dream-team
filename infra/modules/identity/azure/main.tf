data "azurerm_client_config" "current" {}

resource "azurerm_user_assigned_identity" "node" {
  for_each = var.keys

  name                = "${var.name_prefix}-${each.key}"
  resource_group_name = var.resource_group_name
  location            = var.location
}

resource "random_id" "vault" {
  count = var.vault ? 1 : 0

  byte_length = 2
}

resource "azurerm_key_vault" "secrets" {
  count = var.vault ? 1 : 0

  name                       = "${var.name_prefix}-kv-${random_id.vault[0].hex}"
  resource_group_name        = var.resource_group_name
  location                   = var.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  purge_protection_enabled   = false

  tags = {
    iss-prefix = var.name_prefix
  }
}

resource "azurerm_role_assignment" "bastion" {
  count = var.vault ? 1 : 0

  scope                = azurerm_key_vault.secrets[0].id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.node["azure-jump"].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "caller" {
  count = var.vault ? 1 : 0

  scope                = azurerm_key_vault.secrets[0].id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}
