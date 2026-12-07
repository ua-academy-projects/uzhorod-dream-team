locals {
  series = {
    cpu      = { filter = "metric.type = \"compute.googleapis.com/instance/cpu/utilization\" AND ${local.vm_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = ["metric.label.instance_name"], plot = "LINE", legend = "$${metric.labels.instance_name}" }
    memory   = { filter = "metric.type = \"agent.googleapis.com/memory/percent_used\" AND metric.label.state = \"used\" AND ${local.vm_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = ["metadata.system_labels.name"], plot = "LINE", legend = "" }
    disk     = { filter = "metric.type = \"agent.googleapis.com/disk/percent_used\" AND metric.label.state = \"used\" AND ${local.disk_device} AND ${local.vm_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = ["metadata.system_labels.name"], plot = "LINE", legend = "" }
    sql_cpu  = { filter = "metric.type = \"cloudsql.googleapis.com/database/cpu/utilization\" AND ${local.sql_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = [], plot = "LINE", legend = "CPU" }
    sql_mem  = { filter = "metric.type = \"cloudsql.googleapis.com/database/memory/utilization\" AND ${local.sql_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = [], plot = "LINE", legend = "memory" }
    sql_disk = { filter = "metric.type = \"cloudsql.googleapis.com/database/disk/utilization\" AND ${local.sql_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = [], plot = "LINE", legend = "disk" }
    sql_conn = { filter = "metric.type = \"cloudsql.googleapis.com/database/postgresql/num_backends\" AND ${local.sql_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_SUM", group = [], plot = "LINE", legend = "connections" }
  }

  fractions = ["sql_cpu", "sql_mem", "sql_disk"]

  query = {
    for k, v in local.series : k => merge({
      timeSeriesFilter = {
        filter = v.filter
        aggregation = merge({
          alignmentPeriod    = "60s"
          perSeriesAligner   = v.aligner
          crossSeriesReducer = v.reducer
        }, length(v.group) > 0 ? { groupByFields = v.group } : {})
      }
    }, contains(local.fractions, k) ? { unitOverride = "10^2.%" } : {})
  }

  xy = {
    for k, v in local.series : k => {
      xyChart = {
        dataSets = [merge({
          plotType        = v.plot
          targetAxis      = "Y1"
          timeSeriesQuery = local.query[k]
        }, v.legend != "" ? { legendTemplate = v.legend } : {})]
      }
    }
  }

  sql_disk_red = try([{ value = local.thresholds.cloudsql_disk, color = "RED", direction = "ABOVE" }], [])

  sql_disk_scorecard = {
    scorecard = merge({
      gaugeView       = { upperBound = 1 }
      timeSeriesQuery = local.query.sql_disk
    }, length(local.sql_disk_red) > 0 ? { thresholds = local.sql_disk_red } : {})
  }

  table = {
    timeSeriesTable = {
      metricVisualization = "BAR"
      dataSets = [
        { timeSeriesQuery = local.query.disk },
      ]
    }
  }

  rows = [
    {
      height = 16
      tiles = concat(
        length(local.policy_names) > 0 ? [{ title = "Open incidents", incidentList = { policyNames = local.policy_names } }] : [],
        [merge({ title = "Root disk used % now" }, local.table)],
      )
    },
    {
      height = 16
      tiles = [
        merge({ title = "CPU utilization by VM (shared-core VMs can exceed 100%)" }, local.xy.cpu),
        merge({ title = "Memory used % by VM" }, local.xy.memory),
        merge({ title = "Root disk used % by VM" }, local.xy.disk),
      ]
    },
    {
      height = 16
      tiles = slice([
        merge({ title = "Cloud SQL disk used %" }, local.sql_disk_scorecard),
        merge({ title = "Cloud SQL CPU utilization %" }, local.xy.sql_cpu),
        merge({ title = "Cloud SQL memory used %" }, local.xy.sql_mem),
        merge({ title = "Cloud SQL connections" }, local.xy.sql_conn),
      ], 0, local.cloudsql ? 4 : 0)
    },
  ]

  placed_rows = [for row in local.rows : row if length(row.tiles) > 0]
  row_tops    = [for r in range(length(local.placed_rows)) : r == 0 ? 0 : sum([for i in range(r) : local.placed_rows[i].height])]

  tiles = flatten([
    for r, row in local.placed_rows : [
      for c, widget in row.tiles : {
        for k, v in {
          xPos   = c * floor(48 / length(row.tiles))
          yPos   = local.row_tops[r]
          width  = floor(48 / length(row.tiles))
          height = row.height
          widget = widget
        } : k => v if !(contains(["xPos", "yPos"], k) && v == 0)
      }
    ]
  ])

  dashboard_json = jsonencode({
    displayName  = local.dashboard_name
    labels       = { iss-prefix = "" }
    mosaicLayout = { columns = 48, tiles = local.tiles }
  })
}

resource "google_monitoring_dashboard" "this" {
  dashboard_json = local.dashboard_json
}
