# Monitoring in the clouds (config.json monitoring): clouds holds the cloud of the cluster (GCP with either engine, the other
# clouds with a managed cluster only) and the cloud of the database. GCP: the alerts; Azure and AWS have no submodule yet, so
# nothing is created there.
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name                = var.name
  project_id          = var.project_id
  notification_emails = var.notification_emails
  alerts              = var.alerts
  database_enabled    = var.database_enabled
  database_instance   = var.database_instance
}
