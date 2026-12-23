output "gcp" {
  value = try(module.gcp[0], null)
}

output "azure" {
  value = try(module.azure[0], null)
}

output "aws" {
  value = try(module.aws[0], null)
}

output "rules" {
  value = merge(
    { for k, r in try(module.gcp[0].rules, {}) : "gcp/${k}" => r },
    { for k, r in try(module.azure[0].rules, {}) : "azure/${k}" => r },
    { for k, r in try(module.aws[0].rules, {}) : "aws/${k}" => r },
  )
}
