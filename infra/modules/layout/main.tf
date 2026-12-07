locals {
  roles       = { for k, v in var.config.vms : k => v.role }
  vm_keys     = toset(keys(var.config.vms))
  bastion_key = try(one([for k, r in local.roles : k if r == "bastion"]), null)
  server_keys = toset([for k, r in local.roles : k if r == "server"])
  agent_keys  = toset([for k, r in local.roles : k if r == "agent"])
}
