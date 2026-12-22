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
