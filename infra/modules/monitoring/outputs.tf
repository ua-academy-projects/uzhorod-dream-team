output "gcp_dashboard_id" {
  description = "GCP: dashboard ID, or null."
  value       = try(module.gcp[0].dashboard_id, null)
}

output "gcp_notification_channel" {
  description = "GCP: name of the email notification channel, or null."
  value       = try(module.gcp[0].notification_channel, null)
}

output "aws_topic_arn" {
  description = "AWS: SNS topic ARN of the alarms, or null."
  value       = try(module.aws[0].topic_arn, null)
}
