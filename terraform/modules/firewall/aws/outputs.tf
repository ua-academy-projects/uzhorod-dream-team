output "ids" { value = { for k, v in aws_security_group.service : k => v.id } }
