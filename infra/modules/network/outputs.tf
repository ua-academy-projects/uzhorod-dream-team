output "gcp" {
  value = try(module.gcp[0], null)
}

output "azure" {
  value = try(module.azure[0], null)
}

output "aws" {
  value = try(module.aws[0], null)
}
