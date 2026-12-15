output "connection" {
  value = {
    host     = var.private_ip
    port     = 5432
    database = azurerm_postgresql_flexible_server_database.app.name
    user     = var.settings.user
  }
}

output "password" {
  value     = random_password.user.result
  sensitive = true
}

output "database_url" {
  value     = local.database_url
  sensitive = true
}

output "instance_name" {
  value = azurerm_postgresql_flexible_server.db.name
}
