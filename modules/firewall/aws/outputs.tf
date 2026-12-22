output "security_groups" {
  value = { for tag, sg in aws_security_group.role : tag => sg.id }
}

output "api_security_group_id" {
  description = "EKS: the security group of the API, ready: its rule is in place (null without EKS)"
  value       = one(aws_security_group.api[*].id)

  depends_on = [aws_vpc_security_group_ingress_rule.api]
}
