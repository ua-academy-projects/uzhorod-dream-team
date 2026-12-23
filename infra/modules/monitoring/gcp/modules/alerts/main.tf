locals {
  thresholds = { for k, v in var.config.monitoring.alerts : k => v.threshold == null ? "" : format("%g", v.threshold) }

  vm_definitions = {
    agent_missing = {
      title    = "agent missing"
      severity = "CRITICAL"
      kind     = "absent"
      filter   = "${local.vm_filter} AND metric.type = \"agent.googleapis.com/agent/uptime\""
      aligner  = "ALIGN_RATE"
      period   = "60s"
      content  = "A VM sends no Ops Agent metrics: the VM is stopped or the agent stopped. On the VM: `sudo systemctl status google-cloud-ops-agent`; rerun `ansible-playbook ansible/playbooks/site.yml`."
    }
    disk_percent = {
      title    = "disk used"
      severity = "WARNING"
      kind     = "threshold"
      filter   = "${local.vm_filter} AND metric.type = \"agent.googleapis.com/disk/percent_used\" AND metric.label.state = \"used\" AND ${local.disk_device}"
      aligner  = "ALIGN_MEAN"
      period   = "60s"
      content  = "A disk of a VM is more than ${local.thresholds.disk_percent} % used. Check `kubectl top node` and `sudo k3s crictl images`; run `sudo k3s crictl rmi --prune` on the VM or raise `disk_gb` in config.json."
    }
    memory_percent = {
      title    = "memory used"
      severity = "WARNING"
      kind     = "threshold"
      filter   = "${local.vm_filter} AND metric.type = \"agent.googleapis.com/memory/percent_used\" AND metric.label.state = \"used\""
      aligner  = "ALIGN_MEAN"
      period   = "60s"
      content  = "A VM uses more than ${local.thresholds.memory_percent} % of its memory. Check `kubectl top node` and `kubectl top pod -A`; raise `machine_type` in config.json if it stays high."
    }
  }

  sql_definitions = {
    cloudsql_cpu = {
      title    = "Cloud SQL CPU"
      severity = "WARNING"
      kind     = "threshold"
      filter   = "${local.sql_filter} AND metric.type = \"cloudsql.googleapis.com/database/cpu/utilization\""
      aligner  = "ALIGN_MEAN"
      period   = "60s"
      content  = "Cloud SQL CPU utilization is above ${local.thresholds.cloudsql_cpu}. Check Query insights in the console; raise `cloudsql.tier` if it stays high."
    }
    cloudsql_disk = {
      title    = "Cloud SQL disk"
      severity = "WARNING"
      kind     = "threshold"
      filter   = "${local.sql_filter} AND metric.type = \"cloudsql.googleapis.com/database/disk/utilization\""
      aligner  = "ALIGN_MEAN"
      period   = "300s"
      content  = "Cloud SQL disk utilization is above ${local.thresholds.cloudsql_disk}. Raise `cloudsql.disk_gb` and run `terraform -chdir=infra apply`."
    }
  }

  pods   = "{monitored_resource=\"k8s_container\",cluster_name=\"${coalesce(var.cluster_name, "-")}\""
  node   = "{monitored_resource=\"k8s_node\",cluster_name=\"${coalesce(var.cluster_name, "-")}\""
  metric = { for k in ["iss_nginx_requests", "iss_positions", "iss_container_errors"] : k => lookup(var.promql, k, "logging_googleapis_com:user_${k}") }
  hint   = "Check the pods: `kubectl -n iss get pods` and `kubectl -n iss logs deploy/history`; the dashboard rows show which container."

  cluster_definitions = {
    nginx_5xx_share = {
      title    = "nginx 5xx share"
      severity = "WARNING"
      kind     = "promql"
      query    = "sum(rate(${local.metric.iss_nginx_requests}${local.pods},class=\"5\"}[5m])) / sum(rate(${local.metric.iss_nginx_requests}${local.pods}}[5m])) > ${local.thresholds.nginx_5xx_share} and sum(increase(${local.metric.iss_nginx_requests}${local.pods}}[5m])) >= 20"
      content  = "More than ${local.thresholds.nginx_5xx_share} of at least 20 requests to the site end with 5xx. ${local.hint}"
    }
    history_unreachable = {
      title    = "history unreachable"
      severity = "CRITICAL"
      kind     = "promql"
      query    = "sum(increase(${local.metric.iss_nginx_requests}${local.pods},status=~\"502|504\"}[5m])) > 2"
      content  = "nginx answered 502 or 504 at least 3 times: history is down or too slow. ${local.hint}"
    }
    positions_stalled = {
      title    = "positions stalled"
      severity = "CRITICAL"
      kind     = "promql"
      query    = "(sum(increase(${local.metric.iss_positions}${local.pods},event=\"stored\"}[5m])) or vector(0)) < 1"
      content  = "history stored no ISS position in the last 5 minutes. Check `kubectl -n iss logs deploy/fetcher` and `kubectl -n iss logs deploy/history`. Fires once on a new stand until app.yml has finished."
    }
    app_errors = {
      title    = "container errors"
      severity = "WARNING"
      kind     = "promql"
      query    = "sum(increase(${local.metric.iss_container_errors}${local.pods}}[5m])) > ${local.thresholds.app_errors}"
      content  = "More than ${local.thresholds.app_errors} error lines from the iss containers in 5 minutes. The dashboard row Error lines by container shows which one."
    }
    pod_restarts = {
      title    = "pod restarts"
      severity = "WARNING"
      kind     = "promql"
      hold_s   = 0
      query    = "max by (pod_name) (increase(kubernetes_io:container_restart_count${local.pods},namespace_name=\"iss\"}[${max(300, var.config.monitoring.alerts["pod_restarts"].duration_s)}s])) > ${local.thresholds.pod_restarts}"
      content  = "A pod of the app restarted more than ${local.thresholds.pod_restarts} times: it probably crashes in a loop. Check `kubectl -n iss get pods`, `kubectl -n iss describe pod <pod>` and `kubectl -n iss logs <pod> --previous`."
    }
    node_memory_percent = {
      config   = "memory_percent"
      title    = "node memory used"
      severity = "WARNING"
      kind     = "promql"
      query    = "100 * sum by (node_name) (kubernetes_io:node_memory_allocatable_utilization${local.node},memory_type=\"non-evictable\"}) > ${local.thresholds.memory_percent}"
      content  = "A node of ${coalesce(var.cluster_name, "-")} uses more than ${local.thresholds.memory_percent} % of its allocatable memory. Check `kubectl top node` and `kubectl top pod -A`; raise `kubernetes.node_pool.machine_type` or `count`."
    }
    node_disk_percent = {
      config   = "disk_percent"
      title    = "node disk used"
      severity = "WARNING"
      kind     = "promql"
      query    = "100 * sum by (node_name) (kubernetes_io:node_ephemeral_storage_used_bytes${local.node}}) / sum by (node_name) (kubernetes_io:node_ephemeral_storage_total_bytes${local.node}}) > ${local.thresholds.disk_percent}"
      content  = "The ephemeral storage of a node of ${coalesce(var.cluster_name, "-")} is more than ${local.thresholds.disk_percent} % used. Raise `kubernetes.node_pool.disk_gb`."
    }
    node_not_ready = {
      title    = "node not ready"
      severity = "CRITICAL"
      kind     = "absent"
      filter   = "resource.type = \"k8s_node\" AND resource.label.cluster_name = \"${coalesce(var.cluster_name, "-")}\" AND metric.type = \"kubernetes.io/node/cpu/core_usage_time\""
      aligner  = "ALIGN_RATE"
      period   = "60s"
      content  = "A node of ${coalesce(var.cluster_name, "-")} sends no metrics: it is not ready or was removed. Check `kubectl get nodes` and the node pool in the console."
    }
  }

  definitions = merge(local.sql_definitions, var.vm_monitoring ? local.vm_definitions : {}, var.cluster_name != null ? local.cluster_definitions : {})

  policies = {
    for k, d in local.definitions : k => merge({ filter = null, aligner = null, period = null, query = null }, d, local.alerts[lookup(d, "config", k)], try({ duration_s = d.hold_s }, {}))
    if contains(keys(local.alerts), lookup(d, "config", k))
  }
}

resource "google_monitoring_alert_policy" "alert" {
  for_each = local.policies

  display_name          = "${local.prefix} ${each.value.title}"
  combiner              = "OR"
  severity              = each.value.severity
  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]
  user_labels           = local.labels

  conditions {
    display_name = each.value.title

    dynamic "condition_prometheus_query_language" {
      for_each = each.value.kind == "promql" ? [1] : []
      content {
        query                     = each.value.query
        duration                  = "${each.value.duration_s}s"
        evaluation_interval       = "60s"
        disable_metric_validation = true
      }
    }

    dynamic "condition_threshold" {
      for_each = each.value.kind == "threshold" ? [1] : []
      content {
        filter          = each.value.filter
        comparison      = "COMPARISON_GT"
        threshold_value = each.value.threshold
        duration        = "${each.value.duration_s}s"

        aggregations {
          alignment_period   = each.value.period
          per_series_aligner = each.value.aligner
        }
      }
    }

    dynamic "condition_absent" {
      for_each = each.value.kind == "absent" ? [1] : []
      content {
        filter   = each.value.filter
        duration = "${each.value.duration_s}s"

        aggregations {
          alignment_period   = each.value.period
          per_series_aligner = each.value.aligner
        }
      }
    }
  }

  alert_strategy {
    auto_close = "1800s"
  }

  documentation {
    mime_type = "text/markdown"
    subject   = "[${local.prefix}] ${each.value.title}"
    content   = each.value.content
  }
}
