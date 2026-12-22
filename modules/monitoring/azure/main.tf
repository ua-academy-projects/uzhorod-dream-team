# Azure Monitor for the AKS cluster, in the resource group of the deployment (az aks update would put them into
# DefaultRG-<region>, outside the state, left after a destroy).
#   container_metrics: managed Prometheus. The cluster runs the collector (monitor_metrics in modules/kubernetes/azure); here the
#                      Azure Monitor workspace it writes to, the data collection endpoint and rule, the association of the rule
#                      with the cluster, and the recording rules the ready-made dashboards of the portal query. As the Terraform
#                      template of Microsoft does it (recording-rules.yaml names the source); same region as the cluster, so a
#                      private cluster needs no second endpoint.
#   dashboard:         our dashboard of the cluster in the portal, from the platform metrics of AKS (free, there without
#                      container_metrics too).

locals {
  # the names the Azure CLI gives them; a data collection endpoint has up to 44 characters, a rule up to 64
  prometheus_name = "MSProm-${var.location}-${try(var.cluster.name, "")}"
  rule_groups = {
    for key, group in yamldecode(file("${path.module}/recording-rules.yaml")) : key => merge(group, {
      name = "${ { node = "Node", kubernetes = "Kubernetes", ux = "UX" }[key]}RecordingRulesRuleGroup-${try(var.cluster.name, "")}"
    })
  }
  tags = { project = var.name }
}

resource "azurerm_monitor_workspace" "prometheus" {
  count = var.container_metrics ? 1 : 0

  name                = "${var.name}-prometheus"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = local.tags

  lifecycle {
    precondition {
      condition     = var.cluster != null
      error_message = "monitoring.cloud.container_metrics in Azure needs the AKS cluster."
    }
  }
}

resource "azurerm_monitor_data_collection_endpoint" "prometheus" {
  count = var.container_metrics ? 1 : 0

  name                = substr(local.prometheus_name, 0, min(44, length(local.prometheus_name)))
  resource_group_name = var.resource_group_name
  location            = var.location
  kind                = "Linux"
  tags                = local.tags
}

resource "azurerm_monitor_data_collection_rule" "prometheus" {
  count = var.container_metrics ? 1 : 0

  name                        = substr(local.prometheus_name, 0, min(64, length(local.prometheus_name)))
  resource_group_name         = var.resource_group_name
  location                    = var.location
  data_collection_endpoint_id = azurerm_monitor_data_collection_endpoint.prometheus[0].id
  kind                        = "Linux"
  description                 = "Managed Prometheus of ${var.cluster.name}"
  tags                        = local.tags

  destinations {
    monitor_account {
      monitor_account_id = azurerm_monitor_workspace.prometheus[0].id
      name               = "MonitoringAccount1"
    }
  }

  data_flow {
    streams      = ["Microsoft-PrometheusMetrics"]
    destinations = ["MonitoringAccount1"]
  }

  data_sources {
    prometheus_forwarder {
      streams = ["Microsoft-PrometheusMetrics"]
      name    = "PrometheusDataSource"
    }
  }
}

# without it the collector of the cluster has nowhere to send the metrics
resource "azurerm_monitor_data_collection_rule_association" "prometheus" {
  count = var.container_metrics ? 1 : 0

  name                    = local.prometheus_name
  target_resource_id      = var.cluster.id
  data_collection_rule_id = azurerm_monitor_data_collection_rule.prometheus[0].id
  description             = "Managed Prometheus of ${var.cluster.name}: without this association no metrics reach the workspace"
}

resource "azurerm_monitor_alert_prometheus_rule_group" "recording" {
  for_each = { for key, group in local.rule_groups : key => group if var.container_metrics }

  name                = each.value.name
  resource_group_name = var.resource_group_name
  location            = var.location
  cluster_name        = var.cluster.name
  description         = each.value.description
  rule_group_enabled  = true
  interval            = "PT1M"
  scopes              = [azurerm_monitor_workspace.prometheus[0].id, var.cluster.id]
  tags                = local.tags

  dynamic "rule" {
    for_each = each.value.rules

    content {
      enabled    = true
      record     = rule.value.record
      expression = rule.value.expression
      labels     = try(rule.value.labels, null)
    }
  }
}

resource "azurerm_portal_dashboard" "cluster" {
  count = var.dashboard ? 1 : 0

  name                = "${var.name}-cluster"
  resource_group_name = var.resource_group_name
  location            = var.location
  # the portal shows hidden-title as the name of the dashboard
  tags = merge(local.tags, { "hidden-title" = "${var.name}: cluster ${var.cluster.name}" })

  # only the properties of the dashboard (lenses, metadata): the resource has the rest
  dashboard_properties = templatefile("${path.module}/dashboards/cluster.json.tftpl", {
    cluster_id = var.cluster.id
  })

  lifecycle {
    precondition {
      condition     = var.cluster != null
      error_message = "The dashboard needs the AKS cluster."
    }
  }
}
