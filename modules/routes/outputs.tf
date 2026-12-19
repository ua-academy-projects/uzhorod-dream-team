output "azure_private_subnet_id" {
  description = "Azure: the private subnet once it has the NAT gateway. AKS (outbound_type userAssignedNATGateway) needs that before it is created (null without Azure)"
  value       = one(module.azure[*].private_subnet_id)
}
