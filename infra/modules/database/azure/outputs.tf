output "address" {
  description = "The server's host name; inside the VNet it resolves to its private IP (the private DNS zone)"
  value       = azurerm_postgresql_flexible_server.pg.fqdn
}

output "id" {
  value = azurerm_postgresql_flexible_server.pg.id
}
