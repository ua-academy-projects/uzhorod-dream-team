output "application_security_group_ids" {
  description = "Application security group ID per role."
  value       = { for role, asg in azurerm_application_security_group.role : role => asg.id }
}
