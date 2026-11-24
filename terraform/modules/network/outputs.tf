output "gcp_network_id" {
  value = try(module.gcp[0].network_id, null)
}

output "gcp_subnet_id" {
  value = try(module.gcp[0].subnet_id, null)
}

output "aws_vpc_id" {
  value = try(module.aws[0].vpc_id, null)
}

output "aws_subnet_ids" {
  value = try(merge(module.aws[0].public_subnet_ids, module.aws[0].private_subnet_ids), {})
}

output "aws_subnet_zones" {
  value = var.aws_config == null ? {} : {
    for key, subnet in merge(var.aws_config.network.public_subnets, var.aws_config.network.private_subnets) : key => subnet.zone
  }
}
