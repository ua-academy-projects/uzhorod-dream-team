locals {
  router_tag      = "tag:${var.cfg.tailscale.router_tag}"
  auth_key_expiry = lookup(var.cfg.tailscale, "auth_key_expiry_seconds", 3600)
  cidrs           = sort(flatten([for subnets in values(var.cfg.network.subnets) : [for subnet in values(subnets) : subnet.cidr]]))
  load_balancer_grants = [
    for lb in values(try(var.cfg.load_balancers, {})) : {
      src = ["autogroup:admin"]
      dst = ["${lb.private_ip}/32"]
      ip  = [for port in lb.ports : "tcp:${port}"]
    } if try(lb.tailnet, false)
  ]
}

resource "tailscale_acl" "policy" {
  overwrite_existing_content = true

  acl = jsonencode({
    tagOwners = {
      (local.router_tag) = ["autogroup:admin"]
    }
    autoApprovers = {
      routes = { for cidr in local.cidrs : cidr => [local.router_tag] }
    }
    grants = concat([
      { src = ["autogroup:member"], dst = ["autogroup:self"], ip = ["*"] },
      { src = ["autogroup:admin"], dst = [local.router_tag], ip = ["tcp:22"] },
      { src = local.cidrs, dst = local.cidrs, ip = ["*"] },
    ], local.load_balancer_grants)
  })
}

resource "tailscale_tailnet_key" "bastion" {
  for_each = toset(var.topology.active_clouds)

  description         = "${var.cfg.name_prefix} ${each.key} bastion"
  reusable            = false
  ephemeral           = false
  preauthorized       = true
  tags                = [local.router_tag]
  expiry              = local.auth_key_expiry
  recreate_if_invalid = "always"

  depends_on = [tailscale_acl.policy]
}
