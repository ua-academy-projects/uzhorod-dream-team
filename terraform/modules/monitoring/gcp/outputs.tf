output "dashboard_id" {
  description = "ID of the overview dashboard, or null."
  value       = try(google_monitoring_dashboard.overview[0].id, null)
}
output "notification_channel" {
  description = "Name of the email notification channel, or null."
  value       = try(google_monitoring_notification_channel.email[0].name, null)
}
output "uptime_check_id" {
  description = "ID of the UI uptime check, or null."
  value       = try(google_monitoring_uptime_check_config.ui[0].uptime_check_id, null)
}
