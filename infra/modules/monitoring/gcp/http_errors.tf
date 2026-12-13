# nginx 5xx responses: the Ops Agent ships the UI VM's nginx access log
# (receiver monitoring.agent.config.logging.receivers.nginx_access) to Cloud
# Logging; this log-based metric counts error responses and the policy alerts
# when they exceed the configured count within the window.
locals {
  # A map, so a disabled or absent setting never evaluates null attributes.
  http_errors = local.enabled && try(local.config.http_errors.enabled, false) ? { nginx = local.config.http_errors } : {}
}

resource "google_logging_metric" "nginx_5xx" {
  for_each = local.http_errors
  project  = var.config.project_id
  name     = each.value.metric_name
  filter   = "resource.type=\"gce_instance\" AND log_id(\"${each.value.log_name}\") AND httpRequest.status>=500"

  metric_descriptor {
    metric_kind  = "DELTA"
    value_type   = "INT64"
    unit         = "1"
    display_name = "nginx 5xx responses"
  }

  depends_on = [google_project_service.logging]
}

resource "google_monitoring_alert_policy" "nginx_5xx" {
  for_each              = local.http_errors
  project               = var.config.project_id
  display_name          = each.value.alert_name
  combiner              = "OR"
  notification_channels = google_monitoring_notification_channel.email[*].name

  conditions {
    display_name = "nginx 5xx responses above ${each.value.threshold} per ${each.value.window}"
    condition_threshold {
      filter          = "resource.type = \"gce_instance\" AND metric.type = \"logging.googleapis.com/user/${google_logging_metric.nginx_5xx[each.key].name}\""
      comparison      = "COMPARISON_GT"
      threshold_value = each.value.threshold
      duration        = "0s"
      aggregations {
        alignment_period     = each.value.window
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }
      trigger { count = 1 }
    }
  }

  alert_strategy { auto_close = each.value.auto_close }
  documentation {
    mime_type = "text/markdown"
    content   = each.value.documentation
  }
}
