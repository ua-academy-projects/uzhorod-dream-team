output "address" {
  description = "Where the application finds PostgreSQL: the managed database's private address (GCP: an IP, AWS and Azure: a host name), the VM's IP (database.type = vm), or null (no VM runs it)"
  value = (local.managed
    ? one(concat(module.gcp[*].private_ip, module.aws[*].address, module.azure[*].address))
    : local.postgres_vm == null ? null
    : cidrhost(var.config.clouds[coalesce(local.postgres_vm.cloud, local.cloud)].network.subnet_cidr, local.postgres_vm.ip_index)
  )
}

output "azure_id" {
  description = "The managed database's id in Azure, for its charts (null elsewhere)"
  value       = one(module.azure[*].id)
}
