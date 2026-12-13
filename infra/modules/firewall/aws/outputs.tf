output "ids" {
  description = "Security group IDs keyed by network group."
  value       = { for k, v in aws_security_group.service : k => v.id }
}
