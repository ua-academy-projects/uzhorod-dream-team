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
  value = { for key, vm in local.instances : key => (
    vm.cloud == "gcp" ? try(module.compute.gcp_instance_ids[vm.resource_key], null) : try(module.compute.aws_instance_ids[vm.resource_key], null)
  ) }
}

output "public_ips" {
  value = { for key, vm in local.instances : key => (
    vm.cloud == "gcp" ? try(module.compute.gcp_public_ips[vm.resource_key], null) : try(module.compute.aws_public_ips[vm.resource_key], null)
  ) }
}

output "private_ips" {
  description = "Private IPv4 addresses keyed by logical VM role."
  value = { for key, vm in local.instances : key => (
    vm.cloud == "gcp" ? try(module.compute.gcp_private_ips[vm.resource_key], null) : try(module.compute.aws_private_ips[vm.resource_key], null)
  ) }
}

output "private_dns_names" {
  description = "Provider internal DNS names keyed by logical VM role."
  value = { for key, vm in local.instances : key => (
    vm.cloud == "gcp" ? try(module.compute.gcp_private_dns_names[vm.resource_key], null) : try(module.compute.aws_private_dns_names[vm.resource_key], null)
  ) }
}

output "host_groups" {
  description = "Logical Ansible groups mapped to configured VM names."
  value       = { for key, vm in local.instances : key => [key] }
}

output "dns_record_names" {
  description = "Configured DNS record names per provider; empty unless DNS is explicitly configured."
  value = {
    gcp = try(module.dns.gcp_record_names, {})
    aws = try(module.dns.aws_record_names, {})
  }
}

output "cloud_sql_connection_name" { value = module.database.gcp_connection_name }

# Preserve outputs from the former GCP root for existing scripts and operators.
output "artifact_registry" {
  description = "GCP application image repository, retained for compatibility."
  value       = module.registry.gcp_url
}

output "ui_public_ip" {
  description = "Public IP of the configured UI VM, retained for compatibility."
  value = try(local.gcp_instances["ui"], null) != null ? try(module.compute.gcp_public_ips["ui"], null) : try(
    module.compute.aws_public_ips["ui"], null
  )
}

output "bastion_public_ip" {
  description = "Public IP of the GCP Bastion VM, retained for compatibility."
  value       = try(module.compute.gcp_public_ips["bastion"], null)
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
