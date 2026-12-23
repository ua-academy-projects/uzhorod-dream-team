locals {
  kql_ui = <<-KQL
    ContainerLogV2
    | where PodNamespace == "iss" and ContainerName == "ui"
    | extend Line = parse_json(tostring(LogMessage))
    | extend Status = toint(Line.status), Seconds = todouble(Line.request_time)
    | where isnotnull(Status)
  KQL

  kql_stored = <<-KQL
    ContainerLogV2
    | where PodNamespace == "iss" and ContainerName == "history"
    | extend Line = tostring(LogMessage)
    | where Line has "position stored"
  KQL

  kql_pod_memory = <<-KQL
    Perf
    | where ObjectName == "K8SContainer" and CounterName in ("memoryWorkingSetBytes", "memoryLimitBytes")
    | extend PodUid = tostring(split(InstanceName, "/")[-2])
  KQL

  share_bad = 100 * var.config.monitoring.alerts["nginx_5xx_share"].threshold

  workbook = [
    {
      title  = "Status"
      visual = "tiles"
      width  = "100"
      query  = <<-KQL
        let UiLines = materialize(${trimspace(local.kql_ui)});
        let TilePosition = ${trimspace(local.kql_stored)}
        | summarize Latest = max(TimeGenerated)
        | extend Age = now() - Latest
        | project Order = 1, Name = "Last position", Value = iff(isnull(Latest), "none", strcat(tostring(round(Age / 1m, 0)), " min ago")), State = case(isnull(Latest) or Age > 10m, "problem", Age > 5m, "check", "ok");
        let TileRequests = UiLines
        | summarize N = count()
        | project Order = 2, Name = "Requests", Value = tostring(N), State = "info";
        let TileFailed = UiLines
        | summarize Errors = countif(Status >= 500), N = count()
        | extend Share = iff(N == 0, 0.0, 100.0 * Errors / N)
        | project Order = 3, Name = "5xx share", Value = iff(N == 0, "no traffic", strcat(tostring(round(Share, 1)), " %")), State = case(N == 0, "info", Share > ${local.share_bad}, "problem", Share > 0, "check", "ok");
        let TileSlow = UiLines
        | summarize P95 = percentile(Seconds, 95), N = count()
        | project Order = 4, Name = "Response time p95", Value = iff(N == 0, "no traffic", strcat(tostring(round(P95, 2)), " s")), State = case(N == 0, "info", P95 > 1, "check", "ok");
        let TileRestarts = KubePodInventory
        | where Namespace == "iss"
        | summarize R = max(PodRestartCount) - min(PodRestartCount) by PodUid
        | summarize N = sum(R)
        | project Order = 5, Name = "Pod restarts", Value = tostring(coalesce(tolong(N), 0)), State = iff(coalesce(tolong(N), 0) > 0, "check", "ok");
        let TileErrors = ContainerLogV2
        | where PodNamespace == "iss" and tostring(LogMessage) matches regex "${local.errors_re}"
        | summarize N = count()
        | project Order = 6, Name = "Error lines", Value = tostring(N), State = iff(N > 0, "check", "ok");
        union TilePosition, TileRequests, TileFailed, TileSlow, TileRestarts, TileErrors
        | order by Order asc
      KQL
    },
    {
      title  = "Requests by status class"
      visual = "barchart"
      width  = "50"
      query  = <<-KQL
        ${indent(8, trimspace(local.kql_ui))}
        | summarize Requests = count() by Class = strcat(tostring(Status / 100), "xx"), bin(TimeGenerated, {TimeRange:grain})
      KQL
    },
    {
      title  = "Response time (s)"
      visual = "timechart"
      width  = "50"
      query  = <<-KQL
        ${indent(8, trimspace(local.kql_ui))}
        | summarize P50 = percentile(Seconds, 50), P95 = percentile(Seconds, 95) by bin(TimeGenerated, {TimeRange:grain})
      KQL
    },
    {
      title  = "Positions per minute"
      visual = "timechart"
      width  = "50"
      query  = <<-KQL
        ContainerLogV2
        | where PodNamespace == "iss" and ContainerName in ("fetcher", "history")
        | extend Event = extract("position (published|stored)", 1, tostring(LogMessage))
        | where isnotempty(Event)
        | summarize Positions = count() / ({TimeRange:grain} / 1m) by Event, bin(TimeGenerated, {TimeRange:grain})
      KQL
    },
    {
      title  = "Position delay (s)"
      visual = "timechart"
      width  = "50"
      query  = <<-KQL
        ${indent(8, trimspace(local.kql_stored))}
        | extend Measured = unixtime_seconds_todatetime(tolong(extract("timestamp=([0-9]+)", 1, Line)))
        | where isnotnull(Measured)
        | extend Delay = (TimeGenerated - Measured) / 1s
        | summarize Typical = percentile(Delay, 50), Worst = max(Delay) by bin(TimeGenerated, {TimeRange:grain})
      KQL
    },
    {
      title  = "Pods"
      visual = "table"
      width  = "100"
      query  = <<-KQL
        let PodList = KubePodInventory
        | where Namespace == "iss" and TimeGenerated > ago(15m)
        | summarize arg_max(TimeGenerated, Name, PodStatus, PodRestartCount) by PodUid;
        let Capacity = Perf
        | where ObjectName == "K8SNode" and CounterName == "cpuCapacityNanoCores"
        | summarize Total = max(CounterValue) by Computer;
        let CpuShare = Perf
        | where ObjectName == "K8SContainer" and CounterName == "cpuUsageNanoCores" and TimeGenerated > ago(15m)
        | summarize arg_max(TimeGenerated, CounterValue, Computer) by InstanceName
        | summarize Used = sum(CounterValue) by PodUid = tostring(split(InstanceName, "/")[-2]), Computer
        | join kind=inner Capacity on Computer
        | project PodUid, Computer, Cpu = round(100 * Used / Total, 1);
        let MemoryShare = ${trimspace(local.kql_pod_memory)}
        | where TimeGenerated > ago(15m)
        | summarize arg_max(TimeGenerated, CounterValue) by PodUid, InstanceName, CounterName
        | summarize Used = sumif(CounterValue, CounterName == "memoryWorkingSetBytes"), Total = sumif(CounterValue, CounterName == "memoryLimitBytes") by PodUid
        | where Total > 0
        | project PodUid, Memory = round(100 * Used / Total, 1);
        PodList
        | join kind=leftouter CpuShare on PodUid
        | join kind=leftouter MemoryShare on PodUid
        | project Pod = Name, Status = PodStatus, Restarts = PodRestartCount, ["CPU of node"] = Cpu, ["Memory of limit"] = Memory, Node = Computer
        | order by Pod asc
      KQL
    },
    {
      title  = "Pod memory (% of limit)"
      visual = "timechart"
      width  = "50"
      query  = <<-KQL
        let PodNames = KubePodInventory
        | where Namespace == "iss"
        | summarize arg_max(TimeGenerated, Name) by PodUid
        | project PodUid, Pod = Name;
        let PodLimits = ${trimspace(local.kql_pod_memory)}
        | where CounterName == "memoryLimitBytes"
        | summarize Total = max(CounterValue) by InstanceName;
        ${indent(8, trimspace(local.kql_pod_memory))}
        | where CounterName == "memoryWorkingSetBytes"
        | summarize Used = avg(CounterValue) by PodUid, InstanceName, bin(TimeGenerated, {TimeRange:grain})
        | join kind=inner PodLimits on InstanceName
        | summarize Used = sum(Used), Total = sum(Total) by PodUid, TimeGenerated
        | where Total > 0
        | join kind=inner PodNames on PodUid
        | project TimeGenerated, Pod, Percent = round(100 * Used / Total, 1)
      KQL
    },
    {
      title  = "Node CPU and memory (% of node)"
      visual = "timechart"
      width  = "50"
      query  = <<-KQL
        let NodePerf = Perf
        | where ObjectName == "K8SNode" and CounterName in ("cpuUsageNanoCores", "cpuCapacityNanoCores", "memoryWorkingSetBytes", "memoryCapacityBytes")
        | extend Resource = iff(CounterName startswith "cpu", "CPU", "memory");
        let Capacity = NodePerf
        | where CounterName in ("cpuCapacityNanoCores", "memoryCapacityBytes")
        | summarize Total = max(CounterValue) by Computer, Resource;
        NodePerf
        | where CounterName in ("cpuUsageNanoCores", "memoryWorkingSetBytes")
        | summarize Used = avg(CounterValue) by Computer, Resource, bin(TimeGenerated, {TimeRange:grain})
        | join kind=inner Capacity on Computer, Resource
        | where Total > 0
        | project TimeGenerated, Series = strcat(Computer, " ", Resource), Percent = round(100 * Used / Total, 1)
      KQL
    },
    {
      title  = "Last errors and warnings"
      visual = "table"
      width  = "100"
      query  = <<-KQL
        ContainerLogV2
        | where PodNamespace == "iss"
        | extend Line = tostring(LogMessage)
        | extend IsError = Line matches regex "${local.errors_re}"
        | where IsError or Line has "level=WARN"
        | order by TimeGenerated desc
        | take 50
        | project Time = TimeGenerated, Level = iff(IsError, "error", "warning"), Pod = PodName, Message = substring(Line, 0, 500)
      KQL
    },
  ]

  percent_format = { unit = 1, options = { style = "decimal", maximumFractionDigits = 1 } }

  chart_settings = { showLegend = true, showMetrics = false }
  chart_percent  = { ySettings = { min = 0, max = 100, numberFormatSettings = local.percent_format } }

  tile_settings = {
    showBorder        = true
    size              = "auto"
    sortCriteriaField = "Order"
    sortOrderField    = 1
    titleContent      = { columnMatch = "Name", formatter = 1 }
    leftContent       = { columnMatch = "Value", formatter = 1 }
    secondaryContent = {
      columnMatch = "State"
      formatter   = 18
      formatOptions = {
        thresholdsOptions = "colors"
        thresholdsGrid = [
          { operator = "==", thresholdValue = "ok", representation = "green", text = "{0}{1}" },
          { operator = "==", thresholdValue = "check", representation = "orange", text = "{0}{1}" },
          { operator = "==", thresholdValue = "problem", representation = "redBright", text = "{0}{1}" },
          { operator = "Default", representation = "gray", text = "{0}{1}" },
        ]
      }
    }
  }

  grid_settings = {
    formatters = [for c in ["CPU of node", "Memory of limit"] : {
      columnMatch   = c
      formatter     = 4
      formatOptions = { min = 0, max = 100, palette = "blue" }
      numberFormat  = local.percent_format
    }]
  }

  period_item = {
    type = 9
    name = "Period"
    content = {
      version      = "KqlParameterItem/1.0"
      style        = "above"
      queryType    = 0
      resourceType = "microsoft.operationalinsights/workspaces"
      parameters = [{
        id         = uuidv5("url", "iss-workbook/${local.prefix}/period")
        version    = "KqlParameterItem/1.0"
        name       = "TimeRange"
        label      = "Period"
        type       = 4
        isRequired = true
        value      = { durationMs = 3600000 }
        typeSettings = {
          selectableValues = [for h in [1, 4, 12, 24, 72, 168] : { durationMs = h * 3600000 }]
          allowCustom      = false
        }
      }]
    }
  }

  query_items = [for i in local.workbook : {
    type        = 3
    name        = i.title
    customWidth = i.width
    content = merge({
      version                  = "KqlItem/1.0"
      title                    = i.title
      query                    = trimspace(i.query)
      size                     = i.visual == "tiles" ? 4 : 0
      timeContextFromParameter = "TimeRange"
      queryType                = 0
      resourceType             = "microsoft.operationalinsights/workspaces"
      visualization            = i.visual
      },
      i.visual == "tiles" ? { tileSettings = local.tile_settings } : {},
      i.title == "Pods" ? { gridSettings = local.grid_settings } : {},
      contains(["timechart", "barchart"], i.visual) ? {
        chartSettings = merge(local.chart_settings, strcontains(i.title, "(%") ? local.chart_percent : {})
      } : {},
    )
  }]

  workbook_json = jsonencode({
    version             = "Notebook/1.0"
    items               = concat([local.period_item], local.query_items)
    fallbackResourceIds = [var.cluster.workspace_id]
  })
}
