# Alerts of config.json monitoring (GCP only, the cloud of the cluster):
#   nginx_5xx_share: share of 5xx answers of nginx in the osm-frontend pods. The Ops Agent on the workers (ansible role
#                    ian.main.monitoring) sends their access log as the log osm_frontend_access; a log-based metric counts
#                    the requests by status class.
#   cloudsql_disk:   disk utilization of the Cloud SQL instance.
# Notifications go to the email channels of notification_emails (none: the incidents are only in the console).

locals {
  nginx = var.alerts.nginx_5xx_share
  disk  = var.alerts.cloudsql_disk

  # PromQL name of the log-based metric logging.googleapis.com/user/<name>
  requests_metric = "logging_googleapis_com:user_${var.frontend_metric}"
}

resource "google_monitoring_notification_channel" "email" {
  for_each = toset(var.notification_emails)

  project      = var.project_id
  display_name = "${var.name}: ${each.key}"
  type         = "email"
  labels       = { email_address = each.key }
}

resource "google_logging_metric" "frontend_requests" {
  count = local.nginx.enabled ? 1 : 0

  project = var.project_id
  name    = var.frontend_metric
  filter  = "logName=\"projects/${var.project_id}/logs/${var.frontend_log}\" AND jsonPayload.status:*"

  metric_descriptor {
    metric_kind  = "DELTA"
    value_type   = "INT64"
    unit         = "1"
    display_name = "${var.name}: osm-frontend requests"

    labels {
      key         = "status_class"
      value_type  = "STRING"
      description = "First digit of the HTTP status (2, 3, 4, 5)"
    }
  }

  label_extractors = {
    status_class = "REGEXP_EXTRACT(jsonPayload.status, \"^(\\\\d)\")"
  }
}

resource "google_monitoring_alert_policy" "nginx_5xx_share" {
  count = local.nginx.enabled ? 1 : 0

  project               = var.project_id
  display_name          = "${var.name}: nginx 5xx share > ${local.nginx.threshold * 100}%"
  combiner              = "OR"
  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  conditions {
    display_name = "5xx / all requests of osm-frontend"

    # no requests: 0/0 is no data, so no incident
    condition_prometheus_query_language {
      query               = <<-EOT
        sum(rate(${local.requests_metric}{status_class="5"}[5m]))
          / sum(rate(${local.requests_metric}[5m]))
          > ${local.nginx.threshold}
      EOT
      duration            = "${local.nginx.duration_s}s"
      evaluation_interval = "60s"
    }
  }

  documentation {
    content   = "More than ${local.nginx.threshold * 100}% of the answers of nginx in osm-frontend are 5xx. Logs: logName=\"projects/${var.project_id}/logs/${var.frontend_log}\" jsonPayload.status=~\"^5\"."
    mime_type = "text/markdown"
  }

  # the metric must exist before a query may use it
  depends_on = [google_logging_metric.frontend_requests]
}

resource "google_monitoring_alert_policy" "cloudsql_disk" {
  count = local.disk.enabled && var.database_enabled ? 1 : 0

  project               = var.project_id
  display_name          = "${var.name}: Cloud SQL disk > ${local.disk.threshold * 100}%"
  combiner              = "OR"
  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  conditions {
    display_name = "disk utilization of ${var.database_instance}"

    condition_threshold {
      filter          = "resource.type = \"cloudsql_database\" AND resource.labels.database_id = \"${var.project_id}:${var.database_instance}\" AND metric.type = \"cloudsql.googleapis.com/database/disk/utilization\""
      comparison      = "COMPARISON_GT"
      threshold_value = local.disk.threshold
      duration        = "${local.disk.duration_s}s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  documentation {
    content   = "The disk of Cloud SQL ${var.database_instance} is more than ${local.disk.threshold * 100}% full: raise managed_db.disk_size_gb in config.json and terraform apply."
    mime_type = "text/markdown"
  }
}

# Our dashboard of the cluster (config.json monitoring.cloud.dashboards, a GKE cluster only): restarts, CPU and memory of the
# containers of the application, the use of the nodes, from the free system metrics; with container_metrics also the ready
# containers (kube state, PromQL). The ready-made dashboards of GKE are in the console anyway.
resource "google_monitoring_dashboard" "cluster" {
  count = var.dashboard ? 1 : 0

  project = var.project_id
  dashboard_json = templatefile("${path.module}/dashboards/osm.json.tftpl", {
    name              = var.name
    cluster           = var.cluster.name
    location          = var.cluster.location
    namespace         = var.namespace
    container_metrics = var.container_metrics
  })

  lifecycle {
    precondition {
      condition     = !var.dashboard || var.cluster != null
      error_message = "The dashboard needs the GKE cluster."
    }
  }
}
