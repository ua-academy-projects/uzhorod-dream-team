output "application_security_groups" {
  value = { for tag, asg in azurerm_application_security_group.role : tag => asg.id }
}
