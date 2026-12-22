# AKS platform metrics (no agent) and Container Insights logs (the oms_agent add-on
# of the cluster writes them to its Log Analytics workspace).
locals {
  window = "PT${var.alerts.window_minutes}M"
  metric_alerts = {
    node_cpu = {
      title       = "node CPU high"
      metric      = "node_cpu_usage_percentage"
      aggregation = "Average"
      threshold   = var.alerts.node_cpu_percent
      dimensions  = {}
    }
    node_memory = {
      title       = "node memory high"
      metric      = "node_memory_working_set_percentage"
      aggregation = "Average"
      threshold   = var.alerts.node_memory_percent
      dimensions  = {}
    }
    # Pods of our namespaces Pending or Failed for (almost) the whole window, split
    # by namespace: this metric takes only Total or Average, and an average above
    # 0.9 pods means one stayed there, not a pod that was Pending during a rollout.
    pods_not_running = {
      title       = "pods not running"
      metric      = "kube_pod_status_phase"
      aggregation = "Average"
      threshold   = 0.9
      dimensions  = { phase = ["Pending", "Failed"], namespace = var.cluster.namespaces }
    }
  }
  namespaces = join(", ", [for namespace in var.cluster.namespaces : "\"${namespace}\""])
}

resource "azurerm_monitor_action_group" "email" {
  name                = "${var.cluster.name}-alerts"
  resource_group_name = var.azure.resource_group_name
  short_name          = substr(replace(var.cluster.name, "-", ""), 0, 12)
  email_receiver {
    name                    = "operator"
    email_address           = var.azure.email
    use_common_alert_schema = true
  }
}

resource "azurerm_monitor_metric_alert" "cluster" {
  for_each            = local.metric_alerts
  name                = "${var.cluster.name}-${replace(each.key, "_", "-")}"
  resource_group_name = var.azure.resource_group_name
  scopes              = [var.azure.cluster_id]
  description         = "${each.value.title}. ${var.alerts.documentation}"
  severity            = 2
  frequency           = "PT5M"
  window_size         = local.window
  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = each.value.metric
    aggregation      = each.value.aggregation
    operator         = "GreaterThan"
    threshold        = each.value.threshold
    dynamic "dimension" {
      for_each = each.value.dimensions
      content {
        name     = dimension.key
        operator = "Include"
        values   = dimension.value
      }
    }
  }
  action { action_group_id = azurerm_monitor_action_group.email.id }
}

# Restarts per namespace and container, summed over their pods (a pod's counter
# grows; max - min is its restarts in the window).
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "restarts" {
  name                 = "${var.cluster.name}-container-restarts"
  resource_group_name  = var.azure.resource_group_name
  location             = var.azure.location
  scopes               = [var.azure.workspace_id]
  description          = "Containers restarting. ${var.alerts.documentation}"
  severity             = 2
  evaluation_frequency = "PT5M"
  window_duration      = local.window
  criteria {
    query                   = <<-KQL
      KubePodInventory
      | where Namespace in (${local.namespaces}) and isnotempty(ContainerName)
      | extend Container = tostring(split(ContainerName, "/")[-1])
      | summarize PodRestarts = max(ContainerRestartCount) - min(ContainerRestartCount) by Namespace, Container, PodUid
      | summarize Restarts = sum(PodRestarts) by Namespace, Container
    KQL
    time_aggregation_method = "Maximum"
    metric_measure_column   = "Restarts"
    operator                = "GreaterThan"
    threshold               = var.alerts.restarts
    dimension {
      name     = "Namespace"
      operator = "Include"
      values   = ["*"]
    }
    dimension {
      name     = "Container"
      operator = "Include"
      values   = ["*"]
    }
    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }
  action { action_groups = [azurerm_monitor_action_group.email.id] }
}
