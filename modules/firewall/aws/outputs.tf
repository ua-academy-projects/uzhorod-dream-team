output "security_groups" {
  value = { for tag, sg in aws_security_group.role : tag => sg.id }
}
