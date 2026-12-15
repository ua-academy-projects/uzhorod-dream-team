# The tailnet side of the bastions (ansible role ian.main.bastion):
#   - an auth key with the tag of the bastions: reusable and pre-authorized, so a rebuilt bastion logs in by itself;
#   - the policy (manage_acl): the tag, auto-approval of the VPC routes the bastions advertise, members reach everything,
#     subnet_grants between the VPCs (the cluster to a database in another cloud).
# WARNING: tailscale_acl replaces the WHOLE policy file of the tailnet. With rules of your own there, set
# tailscale.manage_acl = false in config.json and add the tagOwners / autoApprovers below to the policy by hand.

resource "tailscale_acl" "policy" {
  count = var.manage_acl ? 1 : 0

  overwrite_existing_content = true

  acl = jsonencode({
    tagOwners = {
      (var.tag) = ["autogroup:admin"]
    }
    autoApprovers = {
      routes = { for cidr in var.routes : cidr => [var.tag] }
    }
    grants = concat(
      [{ src = ["autogroup:member"], dst = ["*"], ip = ["*"] }],
      var.subnet_grants,
    )
  })
}

resource "tailscale_tailnet_key" "bastion" {
  description   = "${var.name} bastions"
  reusable      = true
  ephemeral     = false
  preauthorized = true
  expiry        = var.expiry_days * 86400
  tags          = [var.tag]

  # an expired or revoked key is replaced at the next apply
  recreate_if_invalid = "always"

  # the tag must be in tagOwners before a key may carry it
  depends_on = [tailscale_acl.policy]
}
