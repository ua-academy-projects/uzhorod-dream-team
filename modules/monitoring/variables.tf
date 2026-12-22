variable "clouds" {
  description = "Where to monitor: the cloud of the cluster (GCP with either engine, Azure and AWS with a managed cluster) and the cloud of the database"
  type        = list(string)
}

variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "notification_emails" {
  description = "GCP: where the incidents are sent (config.json monitoring.notification_emails)"
  type        = list(string)
}

variable "alerts" {
  description = "GCP: config.json monitoring.alerts"
  type = object({
    nginx_5xx_share = object({ enabled = bool, threshold = number, duration_s = number })
    cloudsql_disk   = object({ enabled = bool, threshold = number, duration_s = number })
  })
}

variable "database_enabled" {
  description = "GCP: is there a Cloud SQL instance; known at plan time, unlike its name"
  type        = bool
}

variable "database_instance" {
  description = "GCP: name of the Cloud SQL instance (null without one)"
  type        = string
  default     = null
}

variable "networks" {
  description = "Output networks of the network module (Azure: the resource group and its region)"
  type        = any
}

variable "managed_cloud" {
  description = "The cloud of the managed cluster, null for k3s: the layers of monitoring.cloud are made there only"
  type        = string
  default     = null
}

variable "cluster" {
  description = "The managed cluster: { id, name, location } (null for k3s)"
  type        = object({ id = string, name = string, location = string })
  default     = null
}

variable "dashboards" {
  description = "config.json monitoring.cloud.dashboards: our dashboard of the cluster in its cloud"
  type        = bool
}

variable "container_metrics" {
  description = "config.json monitoring.cloud.container_metrics"
  type        = bool
}
