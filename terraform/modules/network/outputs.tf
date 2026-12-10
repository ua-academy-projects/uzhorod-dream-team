output "gcp_network_id" {
  description = "GCP VPC network ID, or null."
  value       = try(module.gcp[0].network_id, null)
}

output "gcp_subnet_id" {
  description = "GCP subnetwork ID, or null."
  value       = try(module.gcp[0].subnet_id, null)
}

output "aws_vpc_id" {
  description = "AWS VPC ID, or null."
  value       = try(module.aws[0].vpc_id, null)
}

output "aws_subnet_ids" {
  description = "All AWS subnet IDs keyed by subnet name."
  value       = try(merge(module.aws[0].public_subnet_ids, module.aws[0].private_subnet_ids), {})
}

output "aws_subnet_zones" {
  description = "Availability zone of each AWS subnet, keyed by subnet name."
  value = var.aws_config == null ? {} : {
    for key, subnet in merge(var.aws_config.network.public_subnets, var.aws_config.network.private_subnets) : key => subnet.zone
  }
}
output "aws_route_table_ids" {
  description = "AWS route table IDs keyed by \"public\"/\"private\"."
  value       = try(module.aws[0].route_table_ids, {})
}
