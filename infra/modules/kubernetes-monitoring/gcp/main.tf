# GKE system metrics (kubernetes.io/*), collected by GKE itself: no agent to run.
locals {
  window     = "${var.alerts.window_minutes * 60}s"
  namespaces = join(", ", [for namespace in var.cluster.namespaces : "\"${namespace}\""])
  container  = "resource.type = \"k8s_container\" AND resource.labels.cluster_name = \"${var.cluster.name}\" AND resource.labels.namespace_name = one_of(${local.namespaces})"
  node       = "resource.type = \"k8s_node\" AND resource.labels.cluster_name = \"${var.cluster.name}\""

  # Each alert: what to watch, how one series is made (aligner), and the grouping
  # (namespace and container across all their pods, or the cluster's nodes).
  policies = {
    container_cpu = {
      title     = "container CPU at its limit"
      filter    = "${local.container} AND metric.type = \"kubernetes.io/container/cpu/limit_utilization\""
      aligner   = "ALIGN_MEAN"
      reducer   = "REDUCE_MEAN"
      group_by  = ["resource.labels.namespace_name", "resource.labels.container_name"]
      threshold = var.alerts.cpu_limit_percent / 100
      duration  = local.window
      period    = "60s"
    }
    container_memory = {
      title     = "container memory near its limit"
      filter    = "${local.container} AND metric.type = \"kubernetes.io/container/memory/limit_utilization\" AND metric.labels.memory_type = \"non-evictable\""
      aligner   = "ALIGN_MEAN"
      reducer   = "REDUCE_MAX"
      group_by  = ["resource.labels.namespace_name", "resource.labels.container_name"]
      threshold = var.alerts.memory_limit_percent / 100
      duration  = local.window
      period    = "60s"
    }
    container_restarts = {
      title     = "containers restarting"
      filter    = "${local.container} AND metric.type = \"kubernetes.io/container/restart_count\""
      aligner   = "ALIGN_DELTA"
      reducer   = "REDUCE_SUM"
      group_by  = ["resource.labels.namespace_name", "resource.labels.container_name"]
      threshold = var.alerts.restarts
      duration  = "0s"
      period    = local.window
    }
    node_cpu = {
      title     = "node CPU high"
      filter    = "${local.node} AND metric.type = \"kubernetes.io/node/cpu/allocatable_utilization\""
      aligner   = "ALIGN_MEAN"
      reducer   = "REDUCE_MEAN"
      group_by  = ["resource.labels.cluster_name"]
      threshold = var.alerts.node_cpu_percent / 100
      duration  = local.window
      period    = "60s"
    }
    node_memory = {
      title     = "node memory high"
      filter    = "${local.node} AND metric.type = \"kubernetes.io/node/memory/allocatable_utilization\" AND metric.labels.memory_type = \"non-evictable\""
      aligner   = "ALIGN_MEAN"
      reducer   = "REDUCE_MEAN"
      group_by  = ["resource.labels.cluster_name"]
      threshold = var.alerts.node_memory_percent / 100
      duration  = local.window
      period    = "60s"
    }
  }
}

# Its own e-mail channel, like the action group (Azure) and SNS topic (AWS): the
# cluster alerts do not depend on the VM monitoring module.
resource "google_monitoring_notification_channel" "email" {
  project      = var.gcp.project_id
  display_name = "${var.cluster.name} alerts"
  type         = "email"
  labels       = { email_address = var.gcp.email }
}

resource "google_monitoring_alert_policy" "cluster" {
  for_each              = local.policies
  project               = var.gcp.project_id
  display_name          = "${var.cluster.name}: ${each.value.title}"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.name]
  conditions {
    display_name = each.value.title
    condition_threshold {
      filter          = each.value.filter
      comparison      = "COMPARISON_GT"
      threshold_value = each.value.threshold
      duration        = each.value.duration
      aggregations {
        alignment_period     = each.value.period
        per_series_aligner   = each.value.aligner
        cross_series_reducer = each.value.reducer
        group_by_fields      = each.value.group_by
      }
      trigger { count = 1 }
    }
  }
  alert_strategy { auto_close = "1800s" }
  documentation {
    mime_type = "text/markdown"
    content   = var.alerts.documentation
  }
}
