# A bastion per cloud in use: regular VMs of the instances module, the only ones with an external IP.
# Tailscale on them (ansible role ian.main.bastion) routes the tailnet into their VPC.
module "instance" {
  source = "../instances"

  clouds          = distinct([for b in values(var.bastions) : b.cloud])
  name            = var.name
  instances       = var.bastions
  networks        = var.networks
  security_groups = var.security_groups
  access          = var.access

  application_security_groups = var.application_security_groups
}
