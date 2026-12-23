locals {
  source  = "SOURCE '${var.cluster.log_group_name}'"
  ui      = "${local.source} | filter kubernetes.container_name = \"ui\" and ispresent(log_processed.status)"
  percent = { left = { min = 0, max = 100, showUnits = false } }
  in_pods = "{ContainerInsights,ClusterName,Namespace,PodName} ClusterName=\"${var.cluster.name}\" Namespace=\"iss\""
  in_node = "{ContainerInsights,ClusterName,InstanceId,NodeName} ClusterName=\"${var.cluster.name}\""

  tiles = [
    { title = "Requests", metrics = [[local.namespace, "requests", { label = "requests", stat = "Sum" }]] },
    {
      title = "5xx share (%)"
      metrics = [
        [{ expression = "IF(total > 0, 100 * errors / total, 0)", id = "share", label = "5xx share" }],
        [local.namespace, "requests_5xx", { id = "errors", stat = "Sum", visible = false }],
        [local.namespace, "requests", { id = "total", stat = "Sum", visible = false }],
      ]
    },
    { title = "Error lines", metrics = [[local.namespace, "error_lines", { label = "error lines", stat = "Sum" }]] },
    { title = "Positions stored", metrics = [[local.namespace, "positions_stored", { label = "positions", stat = "Sum" }]] },
  ]

  log_widgets = [
    {
      title = "Requests by status class"
      view  = "timeSeries"
      place = [0, 7, 12, 6]
      query = "${local.ui} | stats sum(log_processed.status like /^2/) as class_2xx, sum(log_processed.status like /^3/) as class_3xx, sum(log_processed.status like /^4/) as class_4xx, sum(log_processed.status like /^5/) as class_5xx by bin(5m)"
    },
    {
      title = "Response time (s)"
      view  = "timeSeries"
      place = [12, 7, 12, 6]
      query = "${local.ui} | stats pct(log_processed.request_time, 50) as p50, pct(log_processed.request_time, 95) as p95 by bin(5m)"
    },
  ]

  metric_widgets = [
    {
      title  = "Positions per minute"
      place  = [0, 13, 12, 6]
      period = 60
      axis   = { left = { min = 0, showUnits = false } }
      metrics = [
        [local.namespace, "positions_published", { label = "published", stat = "Sum" }],
        [local.namespace, "positions_stored", { label = "stored", stat = "Sum" }],
      ]
    },
    {
      title   = "Pod restarts since start"
      place   = [12, 13, 12, 6]
      period  = 300
      axis    = { left = { min = 0, showUnits = false } }
      metrics = [[{ expression = "SEARCH('${local.in_pods} MetricName=\"pod_number_of_container_restarts\"', 'Maximum', 300)", id = "restarts", label = "$${PROP('Dim.PodName')}" }]]
    },
    {
      title   = "Pod memory (% of limit)"
      place   = [0, 19, 12, 6]
      period  = 300
      axis    = local.percent
      metrics = [[{ expression = "SEARCH('${local.in_pods} MetricName=\"pod_memory_utilization_over_pod_limit\"', 'Average', 300)", id = "memory", label = "$${PROP('Dim.PodName')}" }]]
    },
    {
      title   = "Pod CPU (% of node)"
      place   = [12, 19, 12, 6]
      period  = 300
      axis    = local.percent
      metrics = [[{ expression = "SEARCH('${local.in_pods} MetricName=\"pod_cpu_utilization\"', 'Average', 300)", id = "cpu", label = "$${PROP('Dim.PodName')}" }]]
    },
    {
      title  = "Node CPU, memory and disk (% of node)"
      place  = [0, 25, 24, 6]
      period = 300
      axis   = local.percent
      metrics = [
        for n, m in { CPU = "node_cpu_utilization", disk = "node_filesystem_utilization", memory = "node_memory_utilization" } :
        [{ expression = "SEARCH('${local.in_node} MetricName=\"${m}\"', 'Average', 300)", id = lower(n), label = "$${PROP('Dim.NodeName')} ${n}" }]
      ]
    },
  ]

  errors_table = {
    title = "Last errors and warnings"
    view  = "table"
    place = [0, 31, 24, 8]
    query = "${local.source} | filter log like /${local.errors_re}/ or log like /level=WARN/ | fields @timestamp, kubernetes.pod_name, log | sort @timestamp desc | limit 50"
  }

  log_items = [for w in concat(local.log_widgets, [local.errors_table]) : {
    type       = "log"
    x          = w.place[0]
    y          = w.place[1]
    width      = w.place[2]
    height     = w.place[3]
    properties = { title = w.title, region = var.cluster.region, view = w.view, query = w.query }
  }]

  widget_json = concat(
    [jsonencode({
      type       = "alarm"
      x          = 0
      y          = 0
      width      = 24
      height     = 3
      properties = { title = "Alerts", alarms = [for k in sort(keys(aws_cloudwatch_metric_alarm.alert)) : aws_cloudwatch_metric_alarm.alert[k].arn] }
    })],
    [for i, t in local.tiles : jsonencode({
      type       = "metric"
      x          = i * 6
      y          = 3
      width      = 6
      height     = 4
      properties = { title = t.title, region = var.cluster.region, view = "singleValue", setPeriodToTimeRange = true, period = 300, metrics = t.metrics }
    })],
    [for w in slice(local.log_items, 0, 2) : jsonencode(w)],
    [for w in local.metric_widgets : jsonencode({
      type       = "metric"
      x          = w.place[0]
      y          = w.place[1]
      width      = w.place[2]
      height     = w.place[3]
      properties = { title = w.title, region = var.cluster.region, view = "timeSeries", stacked = false, period = w.period, yAxis = w.axis, metrics = w.metrics }
    })],
    [jsonencode(local.log_items[2])],
  )

  widget_titles  = concat(["Alerts"], local.tiles[*].title, local.log_widgets[*].title, local.metric_widgets[*].title, [local.errors_table.title])
  dashboard_json = "{\"start\":\"-PT1H\",\"widgets\":[${join(",", local.widget_json)}]}"
}
