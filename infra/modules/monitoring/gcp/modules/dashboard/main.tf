locals {
  series = {
    cpu      = { filter = "metric.type = \"agent.googleapis.com/cpu/utilization\" AND metric.label.cpu_state != \"idle\" AND ${local.vm_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_SUM", group = ["metadata.system_labels.name", "metric.label.cpu_number"], mean_over = ["metadata.system_labels.name"], plot = "LINE", legend = "" }
    memory   = { filter = "metric.type = \"agent.googleapis.com/memory/percent_used\" AND metric.label.state = \"used\" AND ${local.vm_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = ["metadata.system_labels.name"], plot = "LINE", legend = "" }
    disk     = { filter = "metric.type = \"agent.googleapis.com/disk/percent_used\" AND metric.label.state = \"used\" AND ${local.disk_device} AND ${local.vm_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = ["metadata.system_labels.name"], plot = "LINE", legend = "" }
    sql_cpu  = { filter = "metric.type = \"cloudsql.googleapis.com/database/cpu/utilization\" AND ${local.sql_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = [], plot = "LINE", legend = "CPU" }
    sql_disk = { filter = "metric.type = \"cloudsql.googleapis.com/database/disk/utilization\" AND ${local.sql_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = [], plot = "LINE", legend = "disk" }
    sql_conn = { filter = "metric.type = \"cloudsql.googleapis.com/database/postgresql/num_backends\" AND ${local.sql_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_SUM", group = [], plot = "LINE", legend = "connections" }
    requests = { filter = "metric.type = \"logging.googleapis.com/user/iss_nginx_requests\" AND ${local.pod_filter}", aligner = "ALIGN_RATE", reducer = "REDUCE_SUM", group = ["metric.label.class"], plot = "STACKED_BAR", legend = "$${metric.labels.class}xx" }
    req_time = { filter = "metric.type = \"logging.googleapis.com/user/iss_nginx_request_time\" AND ${local.pod_filter}", aligner = "ALIGN_PERCENTILE_95", reducer = "REDUCE_MEAN", group = [], plot = "LINE", legend = "p95" }
    stored   = { filter = "metric.type = \"logging.googleapis.com/user/iss_positions\" AND ${local.pod_filter}", aligner = "ALIGN_RATE", reducer = "REDUCE_SUM", group = ["metric.label.event"], plot = "LINE", legend = "$${metric.labels.event}" }
    errors   = { filter = "metric.type = \"logging.googleapis.com/user/iss_container_errors\" AND ${local.pod_filter}", aligner = "ALIGN_RATE", reducer = "REDUCE_SUM", group = ["metric.label.container"], plot = "STACKED_BAR", legend = "$${metric.labels.container}" }
    node_cpu = { filter = "metric.type = \"kubernetes.io/node/cpu/allocatable_utilization\" AND ${local.node_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = ["resource.label.node_name"], plot = "LINE", legend = "$${resource.labels.node_name}" }
    node_mem = { filter = "metric.type = \"kubernetes.io/node/memory/allocatable_utilization\" AND metric.label.memory_type = \"non-evictable\" AND ${local.node_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_SUM", group = ["resource.label.node_name"], plot = "LINE", legend = "$${resource.labels.node_name}" }
    node_eph = { filter = "metric.type = \"kubernetes.io/node/ephemeral_storage/used_bytes\" AND ${local.node_filter}", aligner = "ALIGN_MEAN", reducer = "REDUCE_MEAN", group = ["resource.label.node_name"], plot = "LINE", legend = "$${resource.labels.node_name}" }
  }

  fractions = ["sql_cpu", "sql_disk", "node_cpu", "node_mem"]

  query = {
    for k, v in local.series : k => merge({
      timeSeriesFilter = merge({
        filter = v.filter
        aggregation = merge({
          alignmentPeriod    = "60s"
          perSeriesAligner   = v.aligner
          crossSeriesReducer = v.reducer
        }, length(v.group) > 0 ? { groupByFields = v.group } : {})
        }, try({
          secondaryAggregation = {
            alignmentPeriod    = "60s"
            perSeriesAligner   = "ALIGN_MEAN"
            crossSeriesReducer = "REDUCE_MEAN"
            groupByFields      = v.mean_over
          }
      }, {}))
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

  cluster = var.cluster_name != null

  rows = [
    {
      height = 8
      tiles  = length(local.policy_names) > 0 ? [{ title = "Open incidents", incidentList = { policyNames = local.policy_names } }] : []
    },
    {
      height = 16
      tiles = slice([
        merge({ title = "Requests per second by status class" }, local.xy.requests),
        merge({ title = "Request time p95" }, local.xy.req_time),
        merge({ title = "Positions per second" }, local.xy.stored),
        merge({ title = "Error lines per second by container" }, local.xy.errors),
      ], 0, local.cluster ? 4 : 0)
    },
    {
      height = 16
      tiles = slice([
        merge({ title = "Node CPU used % of allocatable" }, local.xy.node_cpu),
        merge({ title = "Node memory used % of allocatable" }, local.xy.node_mem),
        merge({ title = "Node ephemeral storage used" }, local.xy.node_eph),
      ], 0, local.cluster ? 3 : 0)
    },
    {
      height = 16
      tiles = slice([
        merge({ title = "CPU used % by VM" }, local.xy.cpu),
        merge({ title = "Memory used % by VM" }, local.xy.memory),
        merge({ title = "Root disk used % by VM" }, local.xy.disk),
      ], 0, var.vm_monitoring ? 3 : 0)
    },
    {
      height = 16
      tiles = slice([
        merge({ title = "Cloud SQL disk used %" }, local.sql_disk_scorecard),
        merge({ title = "Cloud SQL CPU utilization %" }, local.xy.sql_cpu),
        merge({ title = "Cloud SQL connections" }, local.xy.sql_conn),
      ], 0, local.cloudsql ? 3 : 0)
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

resource "google_monitoring_dashboard" "overview" {
  dashboard_json = local.dashboard_json
}
