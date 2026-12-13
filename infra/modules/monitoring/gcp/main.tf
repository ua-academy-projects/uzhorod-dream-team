locals {
  enabled           = var.monitoring.enabled
  sql_instance_name = try(var.config.cloud_sql.managed, false) ? var.config.cloud_sql.instance_name : null
  ui_host           = try(coalesce(var.uptime_host, try(var.public_ips["ui"], null)), null)
  agent_accounts    = { for key, email in var.service_account_emails : key => email if local.enabled && var.monitoring.agent.enabled && key != "bastion" && contains(keys(var.instance_ids), key) }
  config            = var.monitoring

  vm_ids      = values(var.instance_ids)
  agent_ids   = [for key, id in var.instance_ids : id if key != "bastion"]
  vm_scope    = "resource.type = \"gce_instance\" AND (${length(local.vm_ids) == 0 ? "resource.labels.instance_id = \"__none__\"" : join(" OR ", [for id in local.vm_ids : "resource.labels.instance_id = \"${id}\""])})"
  agent_scope = "resource.type = \"gce_instance\" AND (${length(local.agent_ids) == 0 ? "resource.labels.instance_id = \"__none__\"" : join(" OR ", [for id in local.agent_ids : "resource.labels.instance_id = \"${id}\""])})"
  sql_scope   = local.sql_instance_name == null ? null : "resource.type = \"cloudsql_database\" AND resource.labels.database_id = \"${var.config.project_id}:${local.sql_instance_name}\""
  scopes      = { vm = local.vm_scope, agent = local.agent_scope, sql = local.sql_scope }
  metrics = { for key, metric in local.config.metrics : key => merge(metric, {
    filter = "${local.scopes[metric.scope]} AND ${metric.filter}"
    }) if local.enabled && metric.enabled && (
    metric.scope == "sql" ? local.sql_instance_name != null :
    metric.scope == "agent" ? length(local.agent_ids) > 0 : length(local.vm_ids) > 0
  ) }

  dashboard_metrics = merge(local.metrics, local.enabled && local.config.uptime_check.enabled ? {
    uptime = {
      scope     = "uptime"
      filter    = "resource.type = \"uptime_url\" AND metric.type = \"monitoring.googleapis.com/uptime_check/check_passed\" AND metric.labels.check_id = \"${google_monitoring_uptime_check_config.ui[0].uptime_check_id}\""
      scale     = 1
      threshold = 0.99
    }
  } : {})
  # A VM moved to another cloud no longer contributes GCE/agent chart series.
  # Filter its widgets before indexing the scorecard's first query.
  dashboard_widgets = [for widget in local.config.dashboard.widgets : widget if
    contains(keys(local.dashboard_metrics), widget.metric) &&
    (widget.service == null ? true : contains(keys(var.instance_ids), widget.service)) &&
    try(widget.service == "bastion" ? local.dashboard_metrics[widget.metric].scope != "agent" : true, false)
  ]
  dashboard_instances = [for widget in local.dashboard_widgets : (
    widget.service != null || strcontains(widget.legend_template, "$${vm_name}") ? [
      for service, id in var.instance_ids : { id = id, name = var.config.compute.instances[service].name }
      if(widget.service == null ? true : widget.service == service) &&
      (local.dashboard_metrics[widget.metric].scope == "vm" || (local.dashboard_metrics[widget.metric].scope == "agent" && service != "bastion"))
    ] : [{ id = null, name = "" }]
  )]
  dashboard_queries = [for index, widget in local.dashboard_widgets : [for instance in local.dashboard_instances[index] : merge({
    timeSeriesFilter = {
      filter = local.dashboard_metrics[widget.metric].scope == "uptime" ? local.dashboard_metrics[widget.metric].filter : "${instance.id == null ? local.scopes[local.dashboard_metrics[widget.metric].scope] : "resource.type = \"gce_instance\" AND resource.labels.instance_id = \"${instance.id}\""} AND ${widget.filter == null ? local.config.metrics[widget.metric].filter : widget.filter}"
      aggregation = merge({
        alignmentPeriod  = local.config.dashboard.alignment_period
        perSeriesAligner = widget.aligner
      }, widget.reducer == "REDUCE_NONE" ? {} : { crossSeriesReducer = widget.reducer }, length(widget.group_by_fields) == 0 ? {} : { groupByFields = widget.group_by_fields })
    }
  }, widget.unit == "" ? {} : { unitOverride = widget.unit }, contains(["donut", "pie"], widget.type) ? { outputFullDuration = true } : {})]]

  # nginx 5xx responses: the Ops Agent ships the UI VM's nginx access log
  # (receiver monitoring.agent.config.logging.receivers.nginx_access) to Cloud
  # Logging; this log-based metric counts error responses and the policy alerts
  # when they exceed the configured count within the window.
  # A map, so a disabled or absent setting never evaluates null attributes.
  http_errors = local.enabled && try(local.config.http_errors.enabled, false) ? { nginx = local.config.http_errors } : {}
}
