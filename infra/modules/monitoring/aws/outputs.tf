output "policies" {
  value = { for k, a in aws_cloudwatch_metric_alarm.alert : k => a.alarm_name }
}

output "alarms" {
  value = { for k, a in local.alarms : k => { threshold = a.threshold, period = a.period, periods = a.periods, missing = a.missing, expression = a.expression } }
}

output "patterns" {
  value = { for k, f in aws_cloudwatch_log_metric_filter.app : k => f.pattern }
}

output "topic_arn" {
  value = one(aws_sns_topic.alerts[*].arn)
}

output "receivers" {
  value = local.emails
}

output "widget_titles" {
  value = tolist(local.widget_titles)
}

output "dashboard_json" {
  value = aws_cloudwatch_dashboard.overview.dashboard_body
}

output "dashboard_url" {
  value = "https://${var.cluster.region}.console.aws.amazon.com/cloudwatch/home?region=${var.cluster.region}#dashboards/dashboard/${aws_cloudwatch_dashboard.overview.dashboard_name}"
}
