locals {
  tags    = { app = var.config.prefix, managed-by = "terraform" }
  first   = sort(keys(var.nodes))[0]
  roles   = distinct(flatten([for node in values(var.nodes) : node.roles]))
  secrets = distinct(flatten([for node in values(var.nodes) : node.secrets]))
}

data "azurerm_subscription" "current" {}

data "azurerm_resource_group" "project" {
  name = var.resource_group
}

resource "azurerm_user_assigned_identity" "control_plane" {
  name                = "${var.config.prefix}-aks"
  resource_group_name = var.resource_group
  location            = var.location
  tags                = local.tags
}

resource "azurerm_user_assigned_identity" "nodes" {
  name                = "${var.config.prefix}-aks-nodes"
  resource_group_name = var.resource_group
  location            = var.location
  tags                = local.tags
}

resource "azurerm_role_assignment" "network" {
  scope                = data.azurerm_resource_group.project.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.control_plane.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "kubelet" {
  scope                = azurerm_user_assigned_identity.nodes.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.control_plane.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "role" {
  for_each             = toset(local.roles)
  scope                = data.azurerm_subscription.current.id
  role_definition_name = each.key
  principal_id         = azurerm_user_assigned_identity.nodes.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "secret" {
  for_each             = toset(local.secrets)
  scope                = var.secret_ids[each.key]
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.nodes.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_kubernetes_cluster" "k8s" {
  name                                = var.config.prefix
  resource_group_name                 = var.resource_group
  location                            = var.location
  dns_prefix                          = var.config.prefix
  sku_tier                            = "Free"
  automatic_upgrade_channel           = "stable"
  private_cluster_enabled             = true
  private_cluster_public_fqdn_enabled = true
  private_dns_zone_id                 = "None"
  tags                                = local.tags

  default_node_pool {
    name                        = replace(local.first, "-", "")
    vm_size                     = var.nodes[local.first].size
    os_disk_size_gb             = var.nodes[local.first].disk_gb
    node_count                  = 1
    vnet_subnet_id              = var.subnet_id
    zones                       = [var.zone]
    temporary_name_for_rotation = "rotation"

    upgrade_settings {
      max_surge = "10%"
    }
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.control_plane.id]
  }

  oms_agent {
    log_analytics_workspace_id      = azurerm_log_analytics_workspace.insights.id
    msi_auth_for_monitoring_enabled = true
  }

  kubelet_identity {
    client_id                 = azurerm_user_assigned_identity.nodes.client_id
    object_id                 = azurerm_user_assigned_identity.nodes.principal_id
    user_assigned_identity_id = azurerm_user_assigned_identity.nodes.id
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    pod_cidr            = var.network.pods_cidr
    service_cidr        = var.network.services_cidr
    dns_service_ip      = cidrhost(var.network.services_cidr, 10)
    outbound_type       = "userDefinedRouting"
  }

  depends_on = [azurerm_role_assignment.network, azurerm_role_assignment.kubelet, azurerm_role_assignment.role, azurerm_role_assignment.secret]
}

resource "azurerm_kubernetes_cluster_node_pool" "node" {
  for_each              = { for name, node in var.nodes : name => node if name != local.first }
  name                  = replace(each.key, "-", "")
  kubernetes_cluster_id = azurerm_kubernetes_cluster.k8s.id
  vm_size               = each.value.size
  os_disk_size_gb       = each.value.disk_gb
  node_count            = 1
  vnet_subnet_id        = var.subnet_id
  zones                 = [var.zone]
  tags                  = local.tags

  upgrade_settings {
    max_surge = "10%"
  }
}

resource "azurerm_log_analytics_workspace" "insights" {
  name                = "${var.config.prefix}-aks"
  resource_group_name = var.resource_group
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

resource "azurerm_monitor_data_collection_rule" "insights" {
  name                = "${var.config.prefix}-aks"
  resource_group_name = var.resource_group
  location            = var.location
  kind                = "Linux"
  tags                = local.tags

  destinations {
    log_analytics {
      name                  = "workspace"
      workspace_resource_id = azurerm_log_analytics_workspace.insights.id
    }
  }

  data_sources {
    extension {
      name           = "ContainerInsightsExtension"
      extension_name = "ContainerInsights"
      streams        = ["Microsoft-KubeEvents", "Microsoft-KubePodInventory"]
      extension_json = jsonencode({ dataCollectionSettings = { interval = "5m", namespaceFilteringMode = "Off" } })
    }
  }

  data_flow {
    streams      = ["Microsoft-KubeEvents", "Microsoft-KubePodInventory"]
    destinations = ["workspace"]
  }
}

resource "azurerm_monitor_data_collection_rule_association" "insights" {
  name                    = "ContainerInsightsExtension"
  target_resource_id      = azurerm_kubernetes_cluster.k8s.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.insights.id
}
