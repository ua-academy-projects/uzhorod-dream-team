output "alert_names" {
  description = "Display names of the alert policies."
  value       = [for policy in google_monitoring_alert_policy.cluster : policy.display_name]
}
