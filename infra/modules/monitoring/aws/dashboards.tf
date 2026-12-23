data "aws_region" "current" {}

locals {
  cluster = "ClusterName=\"${var.config.prefix}\""
  nodes   = var.managed ? "\"${local.namespace}\",ClusterName,InstanceId,NodeName" : "\"${local.namespace}\",ClusterName,NodeName"

  node_charts = [
    for key, metric in local.metrics : {
      title  = "Node ${local.titles[key]} (%)"
      schema = local.nodes
      search = "${local.cluster} MetricName=\"${metric}\""
      stat   = "Maximum"
      label  = "Dim.NodeName"
    }
  ]

  cluster_charts = [
    {
      title  = "API server latency p99 (s)"
      schema = "\"AWS/EKS\",ClusterName"
      search = "${local.cluster} (\"apiserver_request_duration_seconds_GET_P99\" OR \"apiserver_request_duration_seconds_POST_P99\")"
      stat   = "Average"
      label  = "MetricName"
    },
    {
      title  = "Running pods on each node"
      schema = local.nodes
      search = "${local.cluster} MetricName=\"node_number_of_running_pods\""
      stat   = "Maximum"
      label  = "Dim.NodeName"
    },
    {
      title  = "Container restarts of each pod"
      schema = "\"${local.namespace}\",ClusterName,Namespace,PodName"
      search = "${local.cluster} MetricName=\"pod_number_of_container_restarts\""
      stat   = "Maximum"
      label  = "Dim.PodName"
    },
  ]

  database_charts = [
    for title, metric in {
      "Database CPU (%)"           = "CPUUtilization"
      "Database connections"       = "DatabaseConnections"
      "Database free disk (bytes)" = "FreeStorageSpace"
      } : {
      title  = title
      schema = "\"AWS/RDS\",DBInstanceIdentifier"
      search = "DBInstanceIdentifier=\"${var.config.prefix}-pg\" MetricName=\"${metric}\""
      stat   = "Average"
      label  = "MetricName"
    }
  ]

  charts = concat(
    local.node_charts,
    [for chart in local.cluster_charts : chart if var.managed],
    [for chart in local.database_charts : chart if var.database],
  )
}

resource "aws_cloudwatch_dashboard" "cluster" {
  dashboard_name = "${var.config.prefix}-cluster"

  dashboard_body = jsonencode({
    widgets = concat(
      [
        for index, chart in local.charts : {
          type   = "metric"
          x      = (index % 3) * 8
          y      = floor(index / 3) * 6
          width  = 8
          height = 6
          properties = {
            title  = chart.title
            region = data.aws_region.current.region
            period = 60
            yAxis  = { left = { min = 0 } }
            metrics = [[{
              expression = "SEARCH('{${chart.schema}} ${chart.search}', '${chart.stat}', 60)"
              label      = "$${PROP('${chart.label}')}"
            }]]
          }
        }
      ],
      [{
        type   = "log"
        x      = 0
        y      = ceil(length(local.charts) / 3) * 6
        width  = 24
        height = 6
        properties = {
          title  = "Pods that crash or cannot start"
          region = data.aws_region.current.region
          view   = "table"
          query  = "SOURCE '${local.pods_log}' | fields @timestamp, @message | filter @message like /${join("|", local.pods_problems)}/ | sort @timestamp desc | limit 50"
        }
      }],
    )
  })
}
