locals {
  per_node = { alignmentPeriod = "60s", perSeriesAligner = "ALIGN_MEAN", crossSeriesReducer = "REDUCE_SUM", groupByFields = [local.node] }

  charts = {
    for key, node in local.nodes : key => (node.denominator == null
      ? jsonencode({ timeSeriesFilter = { filter = node.filter, aggregation = local.per_node } })
      : jsonencode({ timeSeriesFilterRatio = { numerator = { filter = node.filter, aggregation = local.per_node }, denominator = { filter = node.denominator, aggregation = local.per_node } } })
    )
  }
}

resource "google_monitoring_dashboard" "cluster" {
  dashboard_json = jsonencode({
    displayName = "${var.config.prefix}: cluster"
    mosaicLayout = {
      columns = 12
      tiles = concat(
        [
          for index, key in keys(local.nodes) : {
            xPos   = index * 4
            yPos   = 0
            width  = 4
            height = 4
            widget = {
              title = "Node ${local.nodes[key].title}"
              xyChart = {
                dataSets = [{
                  plotType        = "LINE"
                  timeSeriesQuery = jsondecode(local.charts[key])
                }]
              }
            }
          }
        ],
        [{
          xPos   = 0
          yPos   = 4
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
