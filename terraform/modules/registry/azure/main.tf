resource "azurerm_container_registry" "main" {
  name                = "${var.name}${var.suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Basic"
  admin_enabled       = false
}
