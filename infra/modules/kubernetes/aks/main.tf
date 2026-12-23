resource "azurerm_user_assigned_identity" "aks" {
  name                = "${var.name}-control-plane"
  resource_group_name = var.resource_group_name
  location            = var.location
}

resource "azurerm_role_assignment" "network" {
  scope                = var.vnet_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

resource "azurerm_kubernetes_cluster" "aks" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  dns_prefix          = var.name
  kubernetes_version  = var.kubernetes_version
  sku_tier            = "Free"

  automatic_upgrade_channel           = "patch"
  private_cluster_enabled             = true
  private_cluster_public_fqdn_enabled = true
  private_dns_zone_id                 = "None"
  oidc_issuer_enabled                 = true
  workload_identity_enabled           = false
  local_account_disabled              = false

  api_server_access_profile {
    subnet_id                           = var.apiserver_subnet_id
    virtual_network_integration_enabled = true
  }

  default_node_pool {
    name                        = "system"
    vm_size                     = var.node_pool.machine_type
    node_count                  = var.node_pool.count
    os_disk_size_gb             = var.node_pool.disk_gb
    vnet_subnet_id              = var.subnet_id
    zones                       = [var.zone]
    temporary_name_for_rotation = "rotation"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    pod_cidr            = var.pod_cidr
    service_cidr        = var.service_cidr
    dns_service_ip      = cidrhost(var.service_cidr, 10)
    outbound_type       = "userAssignedNATGateway"
  }

  dynamic "oms_agent" {
    for_each = var.monitoring ? [1] : []
    content {
      log_analytics_workspace_id      = azurerm_log_analytics_workspace.logs[0].id
      msi_auth_for_monitoring_enabled = true
    }
  }

  depends_on = [azurerm_role_assignment.network]
}

locals {
  insights_streams    = ["Microsoft-ContainerLogV2", "Microsoft-KubeNodeInventory", "Microsoft-KubePodInventory", "Microsoft-Perf"]
  insights_namespaces = ["iss"]
}

resource "azurerm_log_analytics_workspace" "logs" {
  count = var.monitoring ? 1 : 0

  name                = "${var.prefix}-logs"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
}

resource "azurerm_monitor_data_collection_rule" "insights" {
  count = var.monitoring ? 1 : 0

  name                = "${var.prefix}-ci"
  resource_group_name = var.resource_group_name
  location            = var.location

  destinations {
    log_analytics {
      name                  = "logs"
      workspace_resource_id = azurerm_log_analytics_workspace.logs[0].id
    }
  }

  data_flow {
    streams      = local.insights_streams
    destinations = ["logs"]
  }

  data_sources {
    extension {
      name           = "ContainerInsightsExtension"
      extension_name = "ContainerInsights"
      streams        = local.insights_streams
      extension_json = jsonencode({
        dataCollectionSettings = {
          interval               = "1m"
          namespaceFilteringMode = "Include"
          namespaces             = local.insights_namespaces
          enableContainerLogV2   = true
        }
      })
    }
  }

  depends_on = [azurerm_kubernetes_cluster.aks]
}

resource "azurerm_monitor_data_collection_rule_association" "insights" {
  count = var.monitoring ? 1 : 0

  name                    = "ContainerInsightsExtension"
  target_resource_id      = azurerm_kubernetes_cluster.aks.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.insights[0].id
}
