output "bastion" {
  value = {
    name        = local.name
    internal_ip = var.spec.ip
    external_ip = aws_eip.external.public_ip
  }
}

output "routes" {
  value = [for r in aws_route.to_peer : { dest = r.destination_cidr_block }]
}

output "policy" {
  value = jsondecode(aws_iam_role_policy.tailscale.policy)
}
