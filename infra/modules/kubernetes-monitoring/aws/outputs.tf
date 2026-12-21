output "alert_names" {
  description = "Names of the CloudWatch alarms."
  value       = [for alarm in aws_cloudwatch_metric_alarm.cluster : alarm.alarm_name]
}
