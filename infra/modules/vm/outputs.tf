output "vms" {
  value = merge(
    { for k, m in module.gcp : k => merge(m.vm, { cloud = "gcp" }) },
    { for k, m in module.azure : k => merge(m.vm, { cloud = "azure" }) },
    { for k, m in module.aws : k => merge(m.vm, { cloud = "aws" }) },
  )
}

output "gcp" {
  value = module.gcp
}
