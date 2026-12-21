locals {
  # Cloud-neutral permission words (kubernetes.node_access) to project roles for the
  # workloads; read_images belongs to the nodes, which pull the images.
  workload_roles = {
    connect_database = "roles/cloudsql.client"
    write_logs       = "roles/logging.logWriter"
    write_metrics    = "roles/monitoring.metricWriter"
  }
  # What a node needs to run, report and pull: nothing more (no default compute account).
  node_roles = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
  ])
  days = { mon = "MO", tue = "TU", wed = "WE", thu = "TH", fri = "FR", sat = "SA", sun = "SU" }
  # Kubernetes service accounts that act as the workload identity: the application
  # pods and External Secrets (it reads Secret Manager for them).
  workload_service_accounts = ["${var.cluster.namespace}/${var.cluster.namespace}", "external-secrets/external-secrets"]
}
