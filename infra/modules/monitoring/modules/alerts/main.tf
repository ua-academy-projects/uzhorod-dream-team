locals {
  thresholds = { for k, v in var.config.monitoring.alerts : k => v.threshold == null ? "" : format("%g", v.threshold) }

  definitions = {
    agent_missing = {
      title    = "agent missing"
      severity = "CRITICAL"
      kind     = "absent"
      filter   = "${local.vm_filter} AND metric.type = \"agent.googleapis.com/agent/uptime\""
      aligner  = "ALIGN_RATE"
      period   = "60s"
      content  = "A VM sends no Ops Agent metrics: the VM is stopped or the agent stopped. On the VM: `sudo systemctl status google-cloud-ops-agent`; rerun `./scripts/ansible.sh site.yml`."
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
      content  = "Cloud SQL disk utilization is above ${local.thresholds.cloudsql_disk}. Raise `cloudsql.disk_gb` and run `./scripts/tf.sh apply`."
    }
  }

  policies = {
    for k, v in local.alerts : k => merge({ filter = null, aligner = null, period = null }, local.definitions[k], v)
  }
}

resource "google_monitoring_alert_policy" "this" {
  for_each = local.policies

  display_name          = "${local.prefix} ${each.value.title}"
  combiner              = "OR"
  severity              = each.value.severity
  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]
  user_labels           = local.labels

  conditions {
    display_name = each.value.title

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
