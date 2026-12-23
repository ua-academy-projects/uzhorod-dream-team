output "bastions" {
  value = merge(
    { for m in module.gcp : "gcp" => m.bastion },
    { for m in module.azure : "azure" => m.bastion },
    { for m in module.aws : "aws" => m.bastion },
  )
}


output "routes" {
  value = merge(
    { for m in module.gcp : "gcp" => m.routes },
    { for m in module.azure : "azure" => m.routes },
    { for m in module.aws : "aws" => m.routes },
  )
}

output "peering_export" {
  value = one(module.gcp[*].peering_export)
}
