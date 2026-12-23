locals {
  prefix = var.config.project.name_prefix
  emails = var.config.monitoring.notification_emails
  alerts = { for k, v in var.config.monitoring.alerts : k => v if v.enabled }
  tags   = { iss-prefix = local.prefix }

  min_requests = 20
  namespace    = "${local.prefix}/app"
  workloads    = ["certbot", "cloudflared", "fetcher", "history", "ui"]
  hint         = "Check the pods: kubectl -n iss get pods, kubectl -n iss logs deploy/history; the dashboard ${local.prefix}-overview shows the log lines."

  errors_re   = "level=ERROR| (ERROR|FATAL|PANIC):|[[](error|crit|alert|emerg)]"
  error_terms = ["level=ERROR", " ERROR:", " FATAL:", " PANIC:", "[error]", "[crit]", "[alert]", "[emerg]"]

  in_iss = "$.kubernetes.namespace_name = \"iss\""
  in_ui  = "${local.in_iss} && $.kubernetes.container_name = \"ui\""
  patterns = {
    requests             = "{ ${local.in_ui} && $.log_processed.status = * }"
    requests_5xx         = "{ ${local.in_ui} && $.log_processed.status = \"5*\" }"
    requests_unreachable = "{ ${local.in_ui} && ($.log_processed.status = \"502\" || $.log_processed.status = \"504\") }"
    positions_stored     = "{ ${local.in_iss} && $.kubernetes.container_name = \"history\" && $.log = \"*position stored*\" }"
    positions_published  = "{ ${local.in_iss} && $.kubernetes.container_name = \"fetcher\" && $.log = \"*position published*\" }"
    error_lines          = "{ ${local.in_iss} && (${join(" || ", [for t in local.error_terms : "$.log = \"*${t}*\""])}) }"
  }

  cluster_dimensions = { ClusterName = var.cluster.name }

  definitions = merge(
    {
      nginx_5xx_share = {
        config     = "nginx_5xx_share"
        title      = "nginx 5xx share"
        content    = "Too many of at least ${local.min_requests} requests to the site end with 5xx. ${local.hint}"
        operator   = "GreaterThanThreshold"
        threshold  = null
        period     = 300
        lookback   = false
        missing    = "notBreaching"
        expression = "IF(total >= ${local.min_requests}, errors / total, 0)"
        metrics = {
          errors = { namespace = local.namespace, name = "requests_5xx", stat = "Sum", dimensions = {} }
          total  = { namespace = local.namespace, name = "requests", stat = "Sum", dimensions = {} }
        }
      }
      history_unreachable = {
        config     = "history_unreachable"
        title      = "history unreachable"
        content    = "nginx answered 502 or 504 at least 3 times: history is down or too slow. ${local.hint}"
        operator   = "GreaterThanThreshold"
        threshold  = 2
        period     = 300
        lookback   = false
        missing    = "notBreaching"
        expression = null
        metrics    = { n = { namespace = local.namespace, name = "requests_unreachable", stat = "Sum", dimensions = {} } }
      }
      positions_stalled = {
        config     = "positions_stalled"
        title      = "positions stalled"
        content    = "history stored no ISS position. Check kubectl -n iss logs deploy/fetcher and kubectl -n iss logs deploy/history. Fires once on a new stand until app.yml has finished."
        operator   = "LessThanThreshold"
        threshold  = 1
        period     = 300
        lookback   = false
        missing    = "breaching"
        expression = null
        metrics    = { n = { namespace = local.namespace, name = "positions_stored", stat = "Sum", dimensions = {} } }
      }
      app_errors = {
        config     = "app_errors"
        title      = "container errors"
        content    = "Too many error lines from the iss containers. ${local.hint}"
        operator   = "GreaterThanThreshold"
        threshold  = null
        period     = 300
        lookback   = false
        missing    = "notBreaching"
        expression = null
        metrics    = { n = { namespace = local.namespace, name = "error_lines", stat = "Sum", dimensions = {} } }
      }
      node_memory_percent = {
        config     = "memory_percent"
        title      = "node memory used"
        content    = "Memory of a node of ${var.cluster.name} is above the threshold. Check kubectl describe nodes."
        operator   = "GreaterThanThreshold"
        threshold  = null
        period     = 300
        lookback   = false
        missing    = "notBreaching"
        expression = null
        metrics    = { n = { namespace = "ContainerInsights", name = "node_memory_utilization", stat = "Maximum", dimensions = local.cluster_dimensions } }
      }
      node_disk_percent = {
        config     = "disk_percent"
        title      = "node disk used"
        content    = "The disk of a node of ${var.cluster.name} is above the threshold. Check kubectl describe nodes."
        operator   = "GreaterThanThreshold"
        threshold  = null
        period     = 300
        lookback   = false
        missing    = "notBreaching"
        expression = null
        metrics    = { n = { namespace = "ContainerInsights", name = "node_filesystem_utilization", stat = "Maximum", dimensions = local.cluster_dimensions } }
      }
      node_not_ready = {
        config     = "node_not_ready"
        title      = "node not ready"
        content    = "A node of ${var.cluster.name} is not ready, or the cluster sends no metrics. Check kubectl get nodes."
        operator   = "GreaterThanThreshold"
        threshold  = 0
        period     = 60
        lookback   = false
        missing    = "breaching"
        expression = null
        metrics    = { n = { namespace = "ContainerInsights", name = "cluster_failed_node_count", stat = "Maximum", dimensions = local.cluster_dimensions } }
      }
    },
    {
      for w in local.workloads : "pod_restarts_${w}" => {
        config     = "pod_restarts"
        title      = "pod restarts ${w}"
        content    = "The ${w} pod restarts again and again: it probably crashes in a loop. Check kubectl -n iss describe deploy/${w} and kubectl -n iss logs deploy/${w} --previous."
        operator   = "GreaterThanThreshold"
        threshold  = null
        period     = 60
        lookback   = true
        missing    = "notBreaching"
        expression = "most - least"
        metrics = {
          most  = { namespace = "ContainerInsights", name = "pod_number_of_container_restarts", stat = "Maximum", dimensions = merge(local.cluster_dimensions, { Namespace = "iss", PodName = w }) }
          least = { namespace = "ContainerInsights", name = "pod_number_of_container_restarts", stat = "Minimum", dimensions = merge(local.cluster_dimensions, { Namespace = "iss", PodName = w }) }
        }
      }
    },
  )

  alarms = {
    for k, d in local.definitions : k => {
      title      = d.title
      content    = d.content
      operator   = d.operator
      threshold  = d.threshold != null ? d.threshold : local.alerts[d.config].threshold
      period     = d.lookback ? max(d.period, ceil(local.alerts[d.config].duration_s / 60) * 60) : d.period
      periods    = d.lookback ? 1 : max(1, ceil(local.alerts[d.config].duration_s / d.period))
      missing    = d.missing
      expression = d.expression
      metrics    = d.metrics
    } if contains(keys(local.alerts), d.config)
  }
}
