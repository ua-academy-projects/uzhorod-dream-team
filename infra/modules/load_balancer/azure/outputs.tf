output "api_address" {
  value = azurerm_lb.api.frontend_ip_configuration[0].private_ip_address
}
