locals {
  router_tag = "tag:${var.cfg.tailscale.router_tag}"
  cidrs      = sort(flatten([for subnets in values(var.cfg.network.subnets) : [for subnet in values(subnets) : subnet.cidr]]))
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
    grants = [
      { src = ["autogroup:member"], dst = ["autogroup:self"], ip = ["*"] },
      { src = ["autogroup:admin"], dst = [local.router_tag], ip = ["tcp:22"] },
      { src = local.cidrs, dst = local.cidrs, ip = ["*"] },
    ]
  })
}
