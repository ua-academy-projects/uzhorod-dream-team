output "connection" {
  value = one(concat(module.gcp[*].connection, module.aws[*].connection, module.azure[*].connection))
}

output "password" {
  value     = one(concat(module.gcp[*].password, module.aws[*].password, module.azure[*].password))
  sensitive = true
}

output "database_url" {
  value     = one(concat(module.gcp[*].database_url, module.aws[*].database_url, module.azure[*].database_url))
  sensitive = true
}

output "instance_name" {
  description = "Name of the database instance (null without one)"
  value       = one(concat(module.gcp[*].instance_name, module.aws[*].instance_name, module.azure[*].instance_name))
}
