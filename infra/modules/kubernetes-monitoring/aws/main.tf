# Container Insights metrics (the amazon-cloudwatch-observability add-on of the
# cluster), per namespace (ClusterName + Namespace) or for the whole cluster.
locals {
  periods = var.alerts.window_minutes / 5
  alarms = merge(
    {
      node_cpu = {
        title      = "node CPU high"
        metric     = "node_cpu_utilization"
        threshold  = var.alerts.node_cpu_percent
        dimensions = { ClusterName = var.cluster.name }
      }
      node_memory = {
        title      = "node memory high"
        metric     = "node_memory_utilization"
        threshold  = var.alerts.node_memory_percent
        dimensions = { ClusterName = var.cluster.name }
      }
    },
    { for namespace in var.cluster.namespaces : "${namespace}_cpu" => {
      title      = "${namespace}: pod CPU at its limit"
      metric     = "pod_cpu_utilization_over_pod_limit"
      threshold  = var.alerts.cpu_limit_percent
      dimensions = { ClusterName = var.cluster.name, Namespace = namespace }
    } },
    { for namespace in var.cluster.namespaces : "${namespace}_memory" => {
      title      = "${namespace}: pod memory near its limit"
      metric     = "pod_memory_utilization_over_pod_limit"
      threshold  = var.alerts.memory_limit_percent
      dimensions = { ClusterName = var.cluster.name, Namespace = namespace }
    } },
  )
}

resource "aws_sns_topic" "alerts" { name = "${var.cluster.name}-alerts" }

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.aws.email
}

resource "aws_cloudwatch_metric_alarm" "cluster" {
  for_each            = local.alarms
  alarm_name          = "${var.cluster.name}-${replace(each.key, "_", "-")}"
  alarm_description   = "${each.value.title}. ${var.alerts.documentation}"
  namespace           = "ContainerInsights"
  metric_name         = each.value.metric
  statistic           = "Average"
  period              = 300
  evaluation_periods  = local.periods
  threshold           = each.value.threshold
  comparison_operator = "GreaterThanThreshold"
  dimensions          = each.value.dimensions
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
  treat_missing_data  = "notBreaching"
}
