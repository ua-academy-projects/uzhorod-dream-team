output "ids" {
  description = "Security group IDs keyed by network group."
  value       = { for k, v in aws_security_group.service : k => v.id }
}

output "bastion_id" {
  description = "Bastion security group ID, or null when there is no AWS bastion."
  value       = try(aws_security_group.bastion[0].id, null)
}
