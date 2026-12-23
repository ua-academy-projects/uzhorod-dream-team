locals {
  chart_node = var.managed ? "resource.label.node_name" : "metadata.system_labels.name"
  per_node   = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN", crossSeriesReducer = "REDUCE_SUM", groupByFields = [local.chart_node] }

  node_charts = [
    for key, node in local.nodes : {
      title = "Node ${node.title} (${node.scale == 1 ? "%" : "1 = 100%"})"
      query = (node.denominator == null
        ? jsonencode({ timeSeriesFilter = { filter = node.filter, aggregation = local.per_node } })
        : jsonencode({ timeSeriesFilterRatio = { numerator = { filter = node.filter, aggregation = local.per_node }, denominator = { filter = node.denominator, aggregation = local.per_node } } })
      )
    }
  ]

  cluster_charts = [
    {
      title = "Running containers on each node"
      query = jsonencode({ timeSeriesFilter = {
        filter      = "resource.type=\"k8s_container\" AND metric.type=\"kubernetes.io/container/uptime\""
        aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN", crossSeriesReducer = "REDUCE_COUNT", groupByFields = ["metadata.system_labels.node_name"] }
      } })
    },
    {
      title = "Container restarts of each pod (in 5 minutes)"
      query = jsonencode({ timeSeriesFilter = {
        filter      = "resource.type=\"k8s_container\" AND metric.type=\"kubernetes.io/container/restart_count\""
        aggregation = { alignmentPeriod = "300s", perSeriesAligner = "ALIGN_DELTA", crossSeriesReducer = "REDUCE_SUM", groupByFields = ["resource.label.pod_name"] }
      } })
    },
  ]

  database_charts = [
    for title, metric in {
      "Database CPU (1 = 100%)"       = "cpu/utilization"
      "Database connections"          = "postgresql/num_backends"
      "Database disk used (1 = 100%)" = "disk/utilization"
      } : {
      title = title
      query = jsonencode({ timeSeriesFilter = {
        filter      = "resource.type=\"cloudsql_database\" AND resource.label.database_id=ends_with(\":${var.config.prefix}-pg\") AND metric.type=\"cloudsql.googleapis.com/database/${metric}\""
        aggregation = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN", crossSeriesReducer = "REDUCE_SUM", groupByFields = ["resource.label.database_id"] }
      } })
    }
  ]

  charts = concat(
    local.node_charts,
    [for chart in local.cluster_charts : chart if var.managed],
    [for chart in local.database_charts : chart if var.database],
  )
}

resource "google_monitoring_dashboard" "cluster" {
  dashboard_json = jsonencode({
    displayName = "${var.config.prefix}: cluster"
    mosaicLayout = {
      columns = 12
      tiles = concat(
        [
          for index, chart in local.charts : {
            xPos   = (index % 3) * 4
            yPos   = floor(index / 3) * 4
            width  = 4
            height = 4
            widget = {
              title   = chart.title
              xyChart = { dataSets = [{ plotType = "LINE", timeSeriesQuery = jsondecode(chart.query) }] }
            }
          }
        ],
        [{
          xPos   = 0
          yPos   = ceil(length(local.charts) / 3) * 4
          width  = 12
          height = 4
          widget = {
            title     = "Pods that crash or cannot start"
            logsPanel = { filter = local.pods }
          }
        }],
      )
    }
  })
}
