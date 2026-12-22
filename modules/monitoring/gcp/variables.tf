variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "notification_emails" {
  description = "Where the incidents are sent (config.json monitoring.notification_emails)"
  type        = list(string)
}

variable "alerts" {
  description = "config.json monitoring.alerts"
  type = object({
    nginx_5xx_share = object({ enabled = bool, threshold = number, duration_s = number })
    cloudsql_disk   = object({ enabled = bool, threshold = number, duration_s = number })
  })
}

variable "database_enabled" {
  description = "Is there a Cloud SQL instance (config.json managed_db.enabled); known at plan time, unlike its name"
  type        = bool
}

variable "database_instance" {
  description = "Name of the Cloud SQL instance (null without one)"
  type        = string
  default     = null
}

variable "frontend_log" {
  description = "Log name the Ops Agent writes the access log of osm-frontend to (receiver id in the ansible role ian.main.monitoring)"
  type        = string
  default     = "osm_frontend_access"
}

variable "frontend_metric" {
  description = "Name of the log-based metric of the osm-frontend requests"
  type        = string
  default     = "osm_frontend_requests"
}

variable "dashboard" {
  description = "Our dashboard of the GKE cluster (config.json monitoring.cloud.dashboards with a managed cluster in GCP)"
  type        = bool
  default     = false
}

variable "cluster" {
  description = "The GKE cluster of the dashboard: { name, location } (null without one)"
  type        = object({ name = string, location = string })
  default     = null
}

variable "container_metrics" {
  description = "config.json monitoring.cloud.container_metrics: the kube state metrics exist, so the dashboard shows them too"
  type        = bool
  default     = false
}

variable "namespace" {
  description = "Namespace of the application (charts/osm; the same name in main.tf and the ansible role platform)"
  type        = string
  default     = "osm"
}
