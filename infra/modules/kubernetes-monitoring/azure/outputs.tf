output "alert_names" {
  description = "Names of the alert rules."
  value       = concat([for alert in azurerm_monitor_metric_alert.cluster : alert.name], [azurerm_monitor_scheduled_query_rules_alert_v2.restarts.name])
}
