locals {
  alerts = var.config.monitoring.alerts
  tags   = { app = var.config.prefix, managed-by = "terraform" }
}

resource "aws_sns_topic" "alerts" {
  name = "${var.config.prefix}-alerts"
  tags = local.tags
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.config.monitoring.email
}

resource "aws_cloudwatch_metric_alarm" "node" {
  for_each            = local.metrics
  alarm_name          = "${var.config.prefix} [${local.alerts[each.key].severity}]: node ${local.titles[each.key]} over ${local.alerts[each.key].threshold}%"
  namespace           = local.namespace
  metric_name         = each.value
  dimensions          = { ClusterName = var.config.prefix }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = local.alerts[each.key].minutes
  comparison_operator = "GreaterThanThreshold"
  threshold           = local.alerts[each.key].threshold
  alarm_actions       = [aws_sns_topic.alerts.arn]
  tags                = local.tags
}

resource "aws_cloudwatch_metric_alarm" "pods" {
  alarm_name          = "${var.config.prefix} [${local.alerts.pods_not_running.severity}]: a pod is not running"
  alarm_description   = "kubectl get pods -A, then kubectl describe pod and kubectl logs for the one that is not Running"
  namespace           = var.config.prefix
  metric_name         = aws_cloudwatch_log_metric_filter.pods.metric_transformation[0].name
  statistic           = "Sum"
  period              = local.alerts.pods_not_running.minutes * 60
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  tags                = local.tags
}
