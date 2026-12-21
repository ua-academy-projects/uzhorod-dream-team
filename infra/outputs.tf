output "placements" {
  description = "Resolved VM placement and sizing, keyed by the YAML instance key."
  value = { for key, vm in local.instances : key => {
    cloud        = vm.cloud
    resource_key = vm.resource_key
    region       = vm.region
    zone         = vm.cloud == "aws" ? local.aws_instances[vm.resource_key].zone : vm.zone
    image        = vm.image
    machine_type = vm.machine_type
    boot_disk    = vm.boot_disk
    data_disks   = vm.data_disks
  } }
}

output "instance_ids" {
  description = "Cloud instance ID keyed by the config.json instance key."
  value       = { for key, vm in local.instances : key => try(local.vm_outputs.instance_ids[vm.cloud][vm.resource_key], null) }
}

output "public_ips" {
  description = "Public IPv4 address keyed by the config.json instance key, or null."
  value       = { for key, vm in local.instances : key => try(local.vm_outputs.public_ips[vm.cloud][vm.resource_key], null) }
}

output "private_ips" {
  description = "Private IPv4 address keyed by the config.json instance key."
  value       = { for key, vm in local.instances : key => try(local.vm_outputs.private_ips[vm.cloud][vm.resource_key], null) }
}

output "private_dns_names" {
  description = "Provider internal DNS name keyed by the config.json instance key (none in Azure)."
  value       = { for key, vm in local.instances : key => try(local.vm_outputs.private_dns_names[vm.cloud][vm.resource_key], null) }
}

output "dns_record_names" {
  description = "Configured DNS record names per provider; empty unless DNS is explicitly configured."
  value = {
    gcp = try(module.dns.gcp_record_names, {})
    aws = try(module.dns.aws_record_names, {})
  }
}

output "cloud_sql_connection_name" {
  description = "Cloud SQL connection name (project:region:instance), or null."
  value       = module.database.gcp_connection_name
}

output "internal_load_balancer_ips" {
  description = "Private frontend addresses of GCP internal load balancers, keyed by name."
  value       = try(module.gcp_load_balancers[0].addresses, {})
}

output "azure" {
  description = "Azure bastion address, VM private addresses, Key Vault, registry and database host."
  value = local.azure_enabled ? {
    bastion_public_ip = try(module.compute.azure_public_ips["bastion"], null)
    bastion_ssh_port  = module.vm_config.azure_bastion.ssh_port
    admin_user        = var.azure_admin_user
    private_ips       = module.compute.azure_private_ips
    key_vault_uri     = module.secrets.azure_vault_uri
    registry          = module.registry.azure_login_server
    database_fqdn     = module.database.azure_fqdn
    database_secret   = module.database.azure_admin_password_secret
  } : null
}

output "kubernetes_cluster" {
  description = "The managed cluster (cloud, name, location, private endpoint), or null with K3s."
  value       = module.kubernetes_cluster.cluster
}
