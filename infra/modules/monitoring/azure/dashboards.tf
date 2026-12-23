locals {
  time = { durationMs = 10800000 }

  node_charts = [
    for key, metric in local.aks : { title = "Node ${local.titles[key]} (%)", type = local.aks_type, id = var.cluster_id, metric = metric, split = "node" }
  ]

  database_charts = [
    { title = "Database CPU (%)", type = local.pg_type, id = var.database_id, metric = "cpu_percent", split = null },
    { title = "Database connections", type = local.pg_type, id = var.database_id, metric = "active_connections", split = null },
    { title = "Database free disk (bytes)", type = local.pg_type, id = var.database_id, metric = "storage_free", split = null },
  ]

  pod_charts = [
    { title = "Running pods on each node", query = "KubePodInventory | where PodStatus == 'Running' | summarize Pods = dcount(PodUid) by bin(TimeGenerated, 5m), Computer" },
    { title = "Container restarts of each pod", query = "KubePodInventory | summarize Restarts = max(ContainerRestartCount) by bin(TimeGenerated, 5m), Name" },
  ]

  metric_charts = concat(
    [for chart in local.node_charts : chart if var.managed],
    [for chart in local.database_charts : chart if var.database],
  )

  log_charts = concat(
    [for key, query in local.k3s : { title = "Node ${local.titles[key]} (%)", query = "${query} | ${local.per_node}" } if !var.managed],
    [for chart in local.pod_charts : chart if var.managed],
  )

  log_item = {
    version                 = "KqlItem/1.0"
    size                    = 0
    queryType               = 0
    resourceType            = "microsoft.operationalinsights/workspaces"
    crossComponentResources = [local.workspace_id]
    timeContext             = local.time
  }

  items = concat(
    [
      for index, chart in local.metric_charts : {
        type        = 10
        name        = "metric-${index}"
        customWidth = "33"
        content = {
          version      = "MetricsItem/2.0"
          chartId      = "metric-${index}"
          title        = chart.title
          size         = 0
          chartType    = 2
          metricScope  = 0
          resourceType = chart.type
          resourceIds  = [chart.id]
          timeContext  = local.time
          metrics      = [{ namespace = chart.type, metric = "${chart.type}--${chart.metric}", aggregation = 4, splitBy = chart.split }]
        }
      }
    ],
    [
      for index, chart in local.log_charts : {
        type        = 3
        name        = "logs-${index}"
        customWidth = "33"
        content     = merge(local.log_item, { title = chart.title, query = chart.query, visualization = "timechart" })
      }
    ],
    [{
      type = 3
      name = "pods"
      content = merge(local.log_item, {
        title         = "Pods that crash or cannot start"
        query         = "${local.pods} | order by TimeGenerated desc | take 50"
        visualization = "table"
      })
    }],
  )
}

resource "azurerm_application_insights_workbook" "cluster" {
  name                = uuidv5("dns", "${var.config.prefix}-cluster")
  display_name        = "${var.config.prefix}: cluster"
  resource_group_name = var.resource_group
  location            = var.location
  tags                = local.tags

  data_json = jsonencode({
    version = "Notebook/1.0"
    items   = local.items
  })
}
