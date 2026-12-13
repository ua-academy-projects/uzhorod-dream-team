locals {
  # Cloud-neutral permission words (config.json) to project roles; read_images is
  # granted on the repository below.
  project_roles = {
    connect_database = "roles/cloudsql.client"
    write_logs       = "roles/logging.logWriter"
    write_metrics    = "roles/monitoring.metricWriter"
  }
}
