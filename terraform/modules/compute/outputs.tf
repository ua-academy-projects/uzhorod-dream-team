locals {
  # Keep output keys configuration-derived even when instance IDs are unknown.
  # Monitoring uses those keys for for_each during the initial plan.
  gcp_instance_keys = var.gcp_config == null ? [] : [for key in keys(var.gcp_config.compute.instances) : key if
    !try(var.gcp_config.compute.filter_unused_postgres, true) || key != "postgres" ||
    var.gcp_config.database.provider != "cloud_sql" || var.gcp_config.application.app_backend != "postgres"
  ]
}

output "gcp_instance_ids" {
  value = { for key in local.gcp_instance_keys : key => module.gcp[0].instance_ids[key] }
}
output "gcp_numeric_instance_ids" {
  value = { for key in local.gcp_instance_keys : key => module.gcp[0].numeric_instance_ids[key] }
}
output "gcp_public_ips" {
  value = { for key in local.gcp_instance_keys : key => module.gcp[0].public_ips[key] if
    coalesce(try(var.gcp_config.compute.instances[key].public_ip, null), try(var.gcp_config.compute.defaults.public_ip, false))
  }
}
output "aws_instance_ids" {
  value = { for key in keys(var.aws_instances) : key => module.aws[0].ids[key] }
}
output "aws_public_ips" {
  value = { for key, vm in var.aws_instances : key => module.aws[0].public_ips[key] if vm.public }
}
output "aws_private_ips" {
  value = { for key in keys(var.aws_instances) : key => module.aws[0].private_ips[key] }
}
output "gcp_private_ips" {
  value = var.gcp_config == null ? {} : module.gcp[0].private_ips
}
output "gcp_private_dns_names" {
  value = var.gcp_config == null ? {} : module.gcp[0].private_dns_names
}
output "aws_private_dns_names" {
  value = length(var.aws_instances) == 0 ? {} : module.aws[0].private_dns_names
}
