output "azure_private_subnet_id" {
  description = "Azure: the private subnet once it has the NAT gateway. AKS (outbound_type userAssignedNATGateway) needs that before it is created (null without Azure)"
  value       = one(module.azure[*].private_subnet_id)
}

output "aws_private_subnet_ids" {
  description = "AWS: zone => private subnet, once it has the NAT gateway and the route to a remote database. EKS needs that before its nodes start (empty without AWS)"
  value       = try(module.aws[0].private_subnet_ids, {})
}
