locals {
  alerts = var.config.monitoring.alerts
  labels = { app = var.config.prefix, managed-by = "terraform" }
}

resource "google_monitoring_notification_channel" "email" {
  display_name = "${var.config.prefix}: e-mail"
  type         = "email"
  user_labels  = local.labels

  labels = {
    email_address = var.config.monitoring.email
  }
}

resource "google_monitoring_alert_policy" "node" {
  for_each              = local.nodes
  display_name          = "${var.config.prefix} [${local.alerts[each.key].severity}]: node ${each.value.title} over ${local.alerts[each.key].threshold}%"
  severity              = local.alerts[each.key].severity
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = local.labels

  conditions {
    display_name = "node ${each.value.title} over ${local.alerts[each.key].threshold}%"

    condition_threshold {
      filter             = each.value.filter
      denominator_filter = each.value.denominator
      comparison         = "COMPARISON_GT"
      threshold_value    = local.alerts[each.key].threshold * each.value.scale
      duration           = "${local.alerts[each.key].minutes * 60}s"

      aggregations {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_MEAN"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = [local.node]
      }

      dynamic "denominator_aggregations" {
        for_each = each.value.denominator == null ? [] : [1]
        content {
          alignment_period     = "60s"
          per_series_aligner   = "ALIGN_MEAN"
          cross_series_reducer = "REDUCE_SUM"
          group_by_fields      = [local.node]
        }
      }
    }
  }

  alert_strategy {
    auto_close = "1800s"
  }
}

resource "google_monitoring_alert_policy" "pods" {
  display_name          = "${var.config.prefix} [${local.alerts.pods_not_running.severity}]: a pod is not running"
  severity              = local.alerts.pods_not_running.severity
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = local.labels

  conditions {
    display_name = "a pod is crashing or cannot start"

    condition_matched_log {
      filter = local.pods
    }
  }

  alert_strategy {
    auto_close = "1800s"

    notification_rate_limit {
      period = "${local.alerts.pods_not_running.minutes * 60}s"
    }
  }

  documentation {
    content = "kubectl get pods -A, then kubectl describe pod and kubectl logs for the one that is not Running"
  }
}
