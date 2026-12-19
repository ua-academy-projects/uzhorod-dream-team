# The ssh key of the VMs (they have no managed identities)
output "access" {
  value = {
    azure = {
      user       = var.ssh_user
      public_key = chomp(file(pathexpand(var.public_key_path)))
    }
  }
}

output "cluster_identity" {
  value = one([for i in azurerm_user_assigned_identity.cluster : {
    id        = i.id
    tenant_id = data.azurerm_client_config.current[0].tenant_id
  }])

  # the cluster waits for both roles
  depends_on = [azurerm_role_assignment.network, azurerm_role_assignment.admin]
}
