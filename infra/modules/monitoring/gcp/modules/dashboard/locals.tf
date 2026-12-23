locals {
  project        = var.config.project.id
  prefix         = var.config.project.name_prefix
  cloudsql       = var.config.app.POSTGRES_BACKEND == "cloudsql"
  dashboard_name = "${local.prefix} overview"

  vm_filter    = var.filters.vm
  sql_filter   = var.filters.sql
  pod_filter   = "resource.type = \"k8s_container\" AND resource.label.cluster_name = \"${coalesce(var.cluster_name, "-")}\""
  node_filter  = "resource.type = \"k8s_node\" AND resource.label.cluster_name = \"${coalesce(var.cluster_name, "-")}\""
  disk_device  = "NOT metric.label.device = monitoring.regex.full_match(\".*(loop[0-9]+|[a-z]1[56])\")"
  policy_names = [for n in var.policy_names : regex("alertPolicies/[^/]+$", n)]

  thresholds = { for k, v in var.config.monitoring.alerts : k => v.threshold if v.threshold != null }
}
