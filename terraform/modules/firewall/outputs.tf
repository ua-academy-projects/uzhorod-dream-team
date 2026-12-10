output "aws_security_group_ids" {
  description = "AWS security group IDs keyed by network group."
  value       = try(module.aws[0].ids, {})
}
output "aws_bastion_security_group_id" {
  description = "Security group of the AWS bastion, or null."
  value       = try(module.aws[0].bastion_id, null)
}

output "azure_application_security_group_ids" {
  description = "Azure application security group ID per role."
  value       = try(module.azure[0].application_security_group_ids, {})
}
