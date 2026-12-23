locals {
  prefix    = var.config.project.name_prefix
  emails    = var.config.monitoring.notification_emails
  alerts    = { for k, v in var.config.monitoring.alerts : k => v if v.enabled }
  severity  = { CRITICAL = 1, WARNING = 2 }
  windows_m = [5, 10, 15, 30, 45, 60]

  min_requests = 20

  errors_re = "level=ERROR| (ERROR|FATAL|PANIC):|[[](error|crit|alert|emerg)]"
  pods      = "ContainerLogV2\n| where PodNamespace == \"iss\""
  ui        = "${local.pods} and ContainerName == \"ui\"\n| extend status = toint(parse_json(tostring(LogMessage)).status)\n| where isnotnull(status)"
  hint      = "Check the pods: `kubectl -n iss get pods` and `kubectl -n iss logs deploy/history`; the workbook ${local.prefix} overview shows which container."

  log_definitions = {
    nginx_5xx_share = {
      title    = "nginx 5xx share"
      severity = "WARNING"
      query    = "${local.ui}\n| summarize errors = countif(status >= 500), total = count()\n| project share = iff(total >= ${local.min_requests}, todouble(errors) / total, 0.0)"
      column   = "share"
      operator = "GreaterThan"
      content  = "More than ${try(local.alerts.nginx_5xx_share.threshold, "")} of at least ${local.min_requests} requests to the site end with 5xx. ${local.hint}"
    }
    history_unreachable = {
      title     = "history unreachable"
      severity  = "CRITICAL"
      query     = "${local.ui}\n| where status in (502, 504)\n| summarize n = count()"
      column    = "n"
      operator  = "GreaterThan"
      threshold = 2
      content   = "nginx answered 502 or 504 at least 3 times: history is down or too slow. ${local.hint}"
    }
    positions_stalled = {
      title     = "positions stalled"
      severity  = "CRITICAL"
      query     = "${local.pods} and ContainerName == \"history\"\n| where tostring(LogMessage) has \"position stored\"\n| summarize n = count()"
      column    = "n"
      operator  = "LessThan"
      threshold = 1
      content   = "history stored no ISS position. Check `kubectl -n iss logs deploy/fetcher` and `kubectl -n iss logs deploy/history`. Fires once on a new stand until app.yml has finished."
    }
    app_errors = {
      title    = "container errors"
      severity = "WARNING"
      query    = "${local.pods}\n| where tostring(LogMessage) matches regex \"${local.errors_re}\"\n| summarize n = count()"
      column   = "n"
      operator = "GreaterThan"
      content  = "More than ${try(local.alerts.app_errors.threshold, "")} error lines from the iss containers. ${local.hint}"
    }
    pod_restarts = {
      title    = "pod restarts"
      severity = "WARNING"
      query    = "KubePodInventory\n| where Namespace == \"iss\"\n| summarize Restarts = max(PodRestartCount) - min(PodRestartCount) by PodUid\n| summarize N = max(Restarts)"
      column   = "N"
      operator = "GreaterThan"
      content  = "A pod of the app restarted more than ${try(local.alerts.pod_restarts.threshold, "")} times: it probably crashes in a loop. Check `kubectl -n iss get pods`, `kubectl -n iss describe pod <pod>` and `kubectl -n iss logs <pod> --previous`."
    }
  }

  metric_definitions = {
    node_memory_percent = {
      config      = "memory_percent"
      title       = "node memory used"
      severity    = "WARNING"
      metric      = "node_memory_working_set_percentage"
      aggregation = "Average"
      dimensions  = { node = ["*"] }
    }
    node_disk_percent = {
      config      = "disk_percent"
      title       = "node disk used"
      severity    = "WARNING"
      metric      = "node_disk_usage_percentage"
      aggregation = "Average"
      dimensions  = { node = ["*"] }
    }
    node_not_ready = {
      config      = "node_not_ready"
      title       = "node not ready"
      severity    = "CRITICAL"
      metric      = "kube_node_status_condition"
      aggregation = "Average"
      threshold   = 0
      dimensions  = { condition = ["Ready"], status2 = ["NotReady"] }
    }
  }

  log_alerts = {
    for k, d in local.log_definitions : k => merge({ threshold = null }, d, {
      threshold                                                = coalesce(try(d.threshold, null), local.alerts[k].threshold)
      duration_s                                               = local.alerts[k].duration_s
      window                                                   = local.iso_window[[for m in local.windows_m : m if m * 60 >= min(3600, max(300, local.alerts[k].duration_s))][0]]
    }) if contains(keys(local.alerts), k)
  }

  iso_window = { for m in local.windows_m : m => m == 60 ? "PT1H" : "PT${m}M" }

  metric_alerts = {
    for k, d in local.metric_definitions : k => merge(d, {
      threshold = try(d.threshold, null) != null ? d.threshold : local.alerts[d.config].threshold
      window    = local.iso_window[[for m in [5, 15, 30, 60] : m if m * 60 >= min(3600, max(300, local.alerts[d.config].duration_s))][0]]
    }) if contains(keys(local.alerts), d.config)
  }
}
