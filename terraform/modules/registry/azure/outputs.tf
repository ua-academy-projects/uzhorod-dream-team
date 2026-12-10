output "id" {
  description = "Container registry ID."
  value       = azurerm_container_registry.main.id
}
output "login_server" {
  description = "Registry host for image references."
  value       = azurerm_container_registry.main.login_server
}
