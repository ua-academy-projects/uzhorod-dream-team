# The cluster's own identity: it joins the nodes to the subnet and manages load balancers.
resource "azurerm_user_assigned_identity" "control_plane" {
  name                = "${var.cluster.name}-aks-control-plane"
  location            = var.location
  resource_group_name = var.resource_group_name
}

resource "azurerm_role_assignment" "subnet" {
  scope                = var.subnet_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.control_plane.principal_id
}

# The nodes' own identity (kubelet): created here, so it can pull from the registry
# before the first node starts. The control plane needs to hand it to the nodes.
resource "azurerm_user_assigned_identity" "kubelet" {
  name                = "${var.cluster.name}-aks-kubelet"
  location            = var.location
  resource_group_name = var.resource_group_name
}

resource "azurerm_role_assignment" "kubelet_operator" {
  scope                = azurerm_user_assigned_identity.kubelet.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.control_plane.principal_id
}

resource "azurerm_role_assignment" "registry" {
  scope                = var.registry_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.kubelet.principal_id
}

# Container Insights: node, pod and container metrics and logs of the cluster.
resource "azurerm_log_analytics_workspace" "cluster" {
  name                = "${var.cluster.name}-aks-logs"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  daily_quota_gb      = var.log_daily_quota_gb
}

# AKS: private API (its name resolves publicly to the private address, so the
# bastion in the VNet reaches it without a private DNS zone), Azure CNI overlay
# with the Cilium dataplane and network policy, workload identity for the pods.
resource "azurerm_kubernetes_cluster" "main" {
  name                = "${var.cluster.name}-aks"
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = var.cluster.name
  kubernetes_version  = var.cluster.version
  sku_tier            = "Free"

  automatic_upgrade_channel = "patch"
  node_os_upgrade_channel   = "NodeImage"

  private_cluster_enabled             = true
  private_cluster_public_fqdn_enabled = true
  private_dns_zone_id                 = "None"

  oidc_issuer_enabled       = true
  workload_identity_enabled = true
  local_account_disabled    = false

  # The system pool. It also runs the application: a small (trial) subscription
  # cannot afford a pool for add-ons only.
  default_node_pool {
    name                        = local.system_pool_name
    vm_size                     = local.system_pool.machine_type
    node_count                  = local.system_pool.count
    os_disk_size_gb             = local.system_pool.disk.size_gb
    vnet_subnet_id              = var.subnet_id
    zones                       = local.system_pool.zones
    temporary_name_for_rotation = "rotation"
    node_labels                 = { pool = local.system_pool_name }
    # AKS's own default, written out so a plan shows no change.
    upgrade_settings {
      max_surge = "10%"
    }
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.control_plane.id]
  }
  kubelet_identity {
    user_assigned_identity_id = azurerm_user_assigned_identity.kubelet.id
    client_id                 = azurerm_user_assigned_identity.kubelet.client_id
    object_id                 = azurerm_user_assigned_identity.kubelet.principal_id
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    pod_cidr            = var.cluster.pod_cidr
    service_cidr        = var.cluster.service_cidr
    dns_service_ip      = cidrhost(var.cluster.service_cidr, 10)
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
  }

  oms_agent {
    log_analytics_workspace_id      = azurerm_log_analytics_workspace.cluster.id
    msi_auth_for_monitoring_enabled = true
  }

  dynamic "maintenance_window_auto_upgrade" {
    for_each = var.cluster.maintenance_window == null ? [] : [var.cluster.maintenance_window]
    content {
      frequency   = length(maintenance_window_auto_upgrade.value.days) == 7 ? "Daily" : "Weekly"
      interval    = 1
      day_of_week = length(maintenance_window_auto_upgrade.value.days) == 7 ? null : local.days[maintenance_window_auto_upgrade.value.days[0]]
      start_time  = maintenance_window_auto_upgrade.value.start_utc
      duration    = maintenance_window_auto_upgrade.value.duration_hours
      utc_offset  = "+00:00"
    }
  }

  depends_on = [azurerm_role_assignment.subnet, azurerm_role_assignment.kubelet_operator, azurerm_role_assignment.registry]
}

# Container Insights with managed-identity auth (oms_agent above) sends only what a
# data collection rule asks for; `az aks` creates one, Terraform must. Without it
# the workspace stays empty and the restart alert never sees a row.
locals {
  insights_streams = [
    "Microsoft-KubePodInventory",  # restarts per container (the restart alert)
    "Microsoft-KubeNodeInventory", # node state
    "Microsoft-KubeEvents",        # scheduling, image pulls, probe failures
    "Microsoft-ContainerLogV2",    # container stdout/stderr
    "Microsoft-KubeMonAgentEvents",
  ]
}

resource "azurerm_monitor_data_collection_rule" "insights" {
  name                = "MSCI-${var.location}-${azurerm_kubernetes_cluster.main.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  destinations {
    log_analytics {
      name                  = "workspace"
      workspace_resource_id = azurerm_log_analytics_workspace.cluster.id
    }
  }
  data_flow {
    streams      = local.insights_streams
    destinations = ["workspace"]
  }
  data_sources {
    extension {
      name           = "ContainerInsightsExtension"
      extension_name = "ContainerInsights"
      streams        = local.insights_streams
      extension_json = jsonencode({
        dataCollectionSettings = {
          interval               = "1m"
          namespaceFilteringMode = "Off"
          enableContainerLogV2   = true
        }
      })
    }
  }
}

resource "azurerm_monitor_data_collection_rule_association" "insights" {
  name                    = "ContainerInsightsExtension"
  target_resource_id      = azurerm_kubernetes_cluster.main.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.insights.id
}

resource "azurerm_kubernetes_cluster_node_pool" "pool" {
  for_each = local.user_pools

  name                  = each.key
  kubernetes_cluster_id = azurerm_kubernetes_cluster.main.id
  mode                  = "User"
  vm_size               = each.value.machine_type
  node_count            = each.value.count
  os_disk_size_gb       = each.value.disk.size_gb
  vnet_subnet_id        = var.subnet_id
  zones                 = each.value.zones
  node_labels           = { pool = each.key }
  upgrade_settings {
    max_surge = "10%"
  }
}
