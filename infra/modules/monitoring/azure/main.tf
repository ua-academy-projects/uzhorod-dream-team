resource "azurerm_monitor_action_group" "email" {
  count = length(local.emails) > 0 ? 1 : 0

  name                = "${local.prefix}-alerts"
  resource_group_name = var.cluster.resource_group_name
  short_name          = substr(local.prefix, 0, 12)

  dynamic "email_receiver" {
    for_each = local.emails
    content {
      name                    = "email-${email_receiver.key}"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "app" {
  for_each = local.log_alerts

  name                    = "${local.prefix}-${replace(each.key, "_", "-")}"
  display_name            = "${local.prefix} ${each.value.title}"
  description             = each.value.content
  resource_group_name     = var.cluster.resource_group_name
  location                = var.cluster.location
  scopes                  = [var.cluster.workspace_id]
  severity                = local.severity[each.value.severity]
  evaluation_frequency    = "PT1M"
  window_duration         = each.value.window
  auto_mitigation_enabled = true
  skip_query_validation   = true

  criteria {
    query                   = each.value.query
    time_aggregation_method = "Maximum"
    metric_measure_column   = each.value.column
    operator                = each.value.operator
    threshold               = each.value.threshold

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  dynamic "action" {
    for_each = azurerm_monitor_action_group.email
    content {
      action_groups = [action.value.id]
    }
  }

  tags = { iss-prefix = local.prefix }
}

resource "azurerm_monitor_metric_alert" "node" {
  for_each = local.metric_alerts

  name                = "${local.prefix}-${replace(each.key, "_", "-")}"
  description         = "${local.prefix} ${each.value.title}: a node of ${var.cluster.name}. Check `kubectl get nodes` and `kubectl top node`."
  resource_group_name = var.cluster.resource_group_name
  scopes              = [var.cluster.id]
  severity            = local.severity[each.value.severity]
  frequency           = "PT1M"
  window_size         = each.value.window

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

  dynamic "action" {
    for_each = azurerm_monitor_action_group.email
    content {
      action_group_id = action.value.id
    }
  }

  tags = { iss-prefix = local.prefix }
}

resource "azurerm_application_insights_workbook" "overview" {
  name                = uuidv5("url", "iss-workbook/${local.prefix}")
  resource_group_name = var.cluster.resource_group_name
  location            = var.cluster.location
  display_name        = "${local.prefix} overview"
  source_id           = lower(var.cluster.workspace_id)

  data_json = local.workbook_json

  tags = { iss-prefix = local.prefix }
}
