locals {
  all = merge(try(module.azure[0].ids, {}), try(module.aws[0].ids, {}))
}

output "ids" {
  value = { for k, v in local.all : k => v if k != "azure-jump" }
}

output "bastion" {
  value = { for k, v in local.all : "azure" => v if k == "azure-jump" }
}

output "azure_vault" {
  value = one(module.azure[*].vault_name)
}
