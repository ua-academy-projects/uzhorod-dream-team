output "policies" {
  value = merge(
    { for k, a in azurerm_monitor_scheduled_query_rules_alert_v2.app : k => a.name },
    { for k, a in azurerm_monitor_metric_alert.node : k => a.name },
  )
}

output "action_group_id" {
  value = one(azurerm_monitor_action_group.email[*].id)
}

output "receivers" {
  value = local.emails
}

output "windows" {
  value = merge(
    { for k, a in local.log_alerts : k => a.window },
    { for k, a in local.metric_alerts : k => a.window },
  )
}

output "queries" {
  value = { for k, a in local.log_alerts : k => a.query }
}

output "dashboard_url" {
  value = "https://portal.azure.com/#@/resource${azurerm_application_insights_workbook.overview.id}/workbook"
}

output "dimensions" {
  value = { for k, a in local.metric_alerts : k => a.dimensions }
}

output "workbook" {
  value = { for i in local.workbook : i.title => i.query }
}

output "workbook_titles" {
  value = tolist([for i in local.workbook : i.title])
}

output "workbook_json" {
  value = azurerm_application_insights_workbook.overview.data_json
}

output "thresholds" {
  value = { for k, a in local.log_alerts : k => a.threshold }
}
