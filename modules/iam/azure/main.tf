# The identity of AKS itself (the control plane) and who administers the cluster. The VMs and the nodes get no roles: the secrets
# and the images are read through Workload Identity Federation. Nothing here for k3s.

# whoever runs Terraform
data "azurerm_client_config" "current" {
  count = var.managed ? 1 : 0
}

resource "azurerm_user_assigned_identity" "cluster" {
  count = var.managed ? 1 : 0

  name                = "${var.name}-aks"
  location            = var.region
  resource_group_name = var.resource_group_name
}

# The subnet, the NAT gateway and the address of the ingress are outside the resource group AKS makes for its nodes
resource "azurerm_role_assignment" "network" {
  count = var.managed ? 1 : 0

  scope                = var.resource_group_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.cluster[0].principal_id
  principal_type       = "ServicePrincipal"
}

# kubectl, helm and Ansible: the local accounts of the cluster are off, access is by Entra ID only. On the resource group, so that
# it exists before the cluster. One administrator: another user running apply would take the role over.
resource "azurerm_role_assignment" "admin" {
  count = var.managed ? 1 : 0

  scope                = var.resource_group_id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = data.azurerm_client_config.current[0].object_id
}
