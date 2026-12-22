data "aws_region" "current" {}

resource "aws_cloudwatch_dashboard" "cluster" {
  dashboard_name = "${var.config.prefix}-cluster"

  dashboard_body = jsonencode({
    widgets = concat(
      [
        for index, key in keys(local.metrics) : {
          type   = "metric"
          x      = index * 8
          y      = 0
          width  = 8
          height = 6
          properties = {
            title   = "Node ${local.titles[key]} (the busiest node)"
            region  = data.aws_region.current.region
            stat    = "Maximum"
            period  = 60
            metrics = [[local.namespace, local.metrics[key], "ClusterName", var.config.prefix]]
          }
        }
      ],
      [{
        type   = "log"
        x      = 0
        y      = 6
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
