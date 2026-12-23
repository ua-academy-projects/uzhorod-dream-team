output "security_group_ids" {
  value = merge(
    { bastion = [aws_security_group.node["bastion"].id] },
    var.managed ? {} : {
      agent  = [aws_security_group.node["node"].id]
      server = [aws_security_group.node["node"].id, aws_security_group.node["server"].id]
    },
    local.eks ? { "eks-api" = [aws_security_group.node["eks-api"].id] } : {},
  )
}

output "rules" {
  value = merge(local.cidr_rules, local.group_rules)
}
