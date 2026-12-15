output "connection" {
  value = {
    host     = aws_db_instance.db.address
    port     = aws_db_instance.db.port
    database = aws_db_instance.db.db_name
    user     = aws_db_instance.db.username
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
  value = aws_db_instance.db.identifier
}
