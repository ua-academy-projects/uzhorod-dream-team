locals {
  # Keep output keys configuration-derived even when instance IDs are unknown.
  # Monitoring uses those keys for for_each during the initial plan.
  gcp_instance_keys = var.gcp_config == null ? [] : [for key in keys(var.gcp_config.compute.instances) : key if
    key != "bastion" && (!try(var.gcp_config.compute.filter_unused_postgres, true) || key != "postgres" ||
    var.gcp_config.database.provider != "cloud_sql" || var.gcp_config.application.app_backend != "postgres")
  ]
}

output "gcp_instance_ids" {
  description = "Terraform IDs of GCP VMs keyed by VM resource key."
  value       = { for key in local.gcp_instance_keys : key => module.gcp[0].instance_ids[key] }
}
output "gcp_numeric_instance_ids" {
  description = "Numeric GCE instance IDs keyed by VM resource key, for monitoring filters."
  value       = { for key in local.gcp_instance_keys : key => module.gcp[0].numeric_instance_ids[key] }
}
output "gcp_public_ips" {
  description = "Public IPs of GCP VMs that have one, keyed by VM resource key."
  value = { for key in local.gcp_instance_keys : key => module.gcp[0].public_ips[key] if
    coalesce(try(var.gcp_config.compute.instances[key].public_ip, null), try(var.gcp_config.compute.defaults.public_ip, false))
  }
}
output "aws_instance_ids" {
  description = "EC2 instance IDs keyed by VM resource key."
  value       = { for key in keys(var.aws_instances) : key => module.aws[0].ids[key] }
}
output "aws_public_ips" {
  description = "Public IPs of AWS VMs that have one, keyed by VM resource key."
  value       = { for key, vm in var.aws_instances : key => module.aws[0].public_ips[key] if vm.public }
}
output "aws_private_ips" {
  description = "Private IPs of AWS VMs keyed by VM resource key."
  value       = { for key in keys(var.aws_instances) : key => module.aws[0].private_ips[key] }
}
output "gcp_private_ips" {
  description = "Private IPs of GCP VMs keyed by VM resource key."
  value       = var.gcp_config == null ? {} : module.gcp[0].private_ips
}
output "gcp_private_dns_names" {
  description = "GCE internal DNS names keyed by VM resource key."
  value       = var.gcp_config == null ? {} : module.gcp[0].private_dns_names
}
output "aws_private_dns_names" {
  description = "EC2 private DNS names keyed by VM resource key."
  value       = length(var.aws_instances) == 0 ? {} : module.aws[0].private_dns_names
}
output "gcp_bastion_private_ip" {
  description = "Private IP of the GCP bastion/router, or null."
  value       = try(module.gcp[0].bastion_private_ip, null)
}
output "aws_bastion_private_ip" {
  description = "Private IP of the AWS bastion/router, or null."
  value       = try(module.aws[0].bastion_private_ip, null)
}
output "aws_bastion_network_interface_id" {
  description = "ENI of the AWS bastion used as the intercloud route target, or null."
  value       = try(module.aws[0].bastion_network_interface_id, null)
}
output "gcp_instance_links" {
  description = "Self link, zone and private IP of each GCP VM, keyed by VM resource key."
  value       = var.gcp_config == null ? {} : module.gcp[0].instance_links
}

output "gcp_bastion_name" {
  description = "Name of the GCP bastion VM (an implicit dependency on the VM for IAP access), or null."
  value       = try(module.gcp[0].bastion_name, null)
}

output "azure_principal_ids" {
  description = "Managed identity per Azure VM."
  value       = try(module.azure[0].principal_ids, {})
}
output "azure_private_ips" {
  description = "Private address per Azure VM."
  value       = try(module.azure[0].private_ips, {})
}
output "azure_public_ips" {
  description = "Public address per Azure VM that has one (the bastion)."
  value       = try(module.azure[0].public_ips, {})
}
