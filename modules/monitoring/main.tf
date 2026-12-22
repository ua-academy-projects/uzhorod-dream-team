# Monitoring in the clouds (config.json monitoring): clouds holds the cloud of the cluster (GCP with either engine, the other
# clouds with a managed cluster only) and the cloud of the database. Only the cloud of a managed cluster gets the layers of
# monitoring.cloud (the metrics of the containers, our dashboard of the cluster). GCP: also the alerts. AWS has no submodule yet.
module "gcp" {
  source = "./gcp"
  count  = contains(var.clouds, "gcp") ? 1 : 0

  name                = var.name
  project_id          = var.project_id
  notification_emails = var.notification_emails
  alerts              = var.alerts
  database_enabled    = var.database_enabled
  database_instance   = var.database_instance

  dashboard         = var.dashboards && var.managed_cloud == "gcp"
  cluster           = var.managed_cloud == "gcp" ? var.cluster : null
  container_metrics = var.container_metrics
}

module "azure" {
  source = "./azure"
  count  = contains(var.clouds, "azure") ? 1 : 0

  name                = var.name
  resource_group_name = var.networks.azure.resource_group_name
  location            = var.networks.azure.region

  cluster           = var.managed_cloud == "azure" ? var.cluster : null
  container_metrics = var.container_metrics && var.managed_cloud == "azure"
  dashboard         = var.dashboards && var.managed_cloud == "azure"
}
