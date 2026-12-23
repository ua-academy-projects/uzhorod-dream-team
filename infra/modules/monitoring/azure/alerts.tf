locals {
  alerts   = var.config.monitoring.alerts
  tags     = { app = var.config.prefix, managed-by = "terraform" }
  severity = { CRITICAL = 0, ERROR = 1, WARNING = 2 }
}

resource "azurerm_monitor_action_group" "email" {
  name                = "${var.config.prefix}-alerts"
  resource_group_name = var.resource_group
  short_name          = substr(var.config.prefix, 0, 12)
  tags                = local.tags

  email_receiver {
    name                    = "email"
    email_address           = var.config.monitoring.email
    use_common_alert_schema = true
  }
}

resource "azurerm_monitor_metric_alert" "node" {
  for_each            = { for key, metric in local.aks : key => metric if var.managed }
  name                = "${var.config.prefix}-node-${replace(each.key, "_", "-")}"
  description         = "Node ${local.titles[each.key]} over ${local.alerts[each.key].threshold}%"
  resource_group_name = var.resource_group
  scopes              = [var.cluster_id]
  severity            = local.severity[local.alerts[each.key].severity]
  frequency           = "PT1M"
  window_size         = "PT${local.alerts[each.key].minutes}M"
  tags                = local.tags

  criteria {
    metric_namespace       = "Microsoft.ContainerService/managedClusters"
    metric_name            = each.value
    aggregation            = "Average"
    operator               = "GreaterThan"
    threshold              = local.alerts[each.key].threshold
    skip_metric_validation = true

    dimension {
      name     = "node"
      operator = "Include"
      values   = ["*"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.email.id
  }
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "node" {
  for_each              = { for key, query in local.k3s : key => query if !var.managed }
  name                  = "${var.config.prefix}-node-${replace(each.key, "_", "-")}"
  description           = "Node ${local.titles[each.key]} over ${local.alerts[each.key].threshold}%"
  resource_group_name   = var.resource_group
  location              = var.location
  scopes                = [local.workspace_id]
  severity              = local.severity[local.alerts[each.key].severity]
  evaluation_frequency  = "PT5M"
  window_duration       = "PT${local.alerts[each.key].minutes}M"
  skip_query_validation = true
  tags                  = local.tags

  criteria {
    query                   = "${each.value} | ${local.per_node}"
    metric_measure_column   = "Percent"
    time_aggregation_method = "Average"
    operator                = "GreaterThan"
    threshold               = local.alerts[each.key].threshold

    dimension {
      name     = "Computer"
      operator = "Include"
      values   = ["*"]
    }
  }

  action {
    action_groups = [azurerm_monitor_action_group.email.id]
  }
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "pods" {
  name                  = "${var.config.prefix}-pods-not-running"
  description           = "A pod is not running: kubectl get pods -A, then kubectl describe pod and kubectl logs"
  resource_group_name   = var.resource_group
  location              = var.location
  scopes                = [local.workspace_id]
  severity              = local.severity[local.alerts.pods_not_running.severity]
  evaluation_frequency  = "PT5M"
  window_duration       = "PT${local.alerts.pods_not_running.minutes}M"
  skip_query_validation = true
  tags                  = local.tags

  criteria {
    query                   = local.pods
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [azurerm_monitor_action_group.email.id]
  }
}
