variable "cluster" {
  description = "The managed cluster: its real name (alert names start with it) and the namespaces Data Monitor owns (alerts cover only those)."
  type = object({
    name       = string
    namespaces = list(string)
  })
}

variable "alerts" {
  description = "monitoring.json kubernetes: thresholds in percent, the window that must stay above them, restarts per window."
  type = object({
    window_minutes       = number
    cpu_limit_percent    = number
    memory_limit_percent = number
    node_cpu_percent     = number
    node_memory_percent  = number
    restarts             = number
    documentation        = string
  })
  validation {
    condition     = contains([5, 15, 30, 60], var.alerts.window_minutes)
    error_message = "window_minutes must be 5, 15, 30 or 60 (an Azure alert window)."
  }
}

variable "gcp" {
  description = "GKE: Cloud Monitoring alert policies on the built-in GKE metrics, or null."
  type = object({
    project_id            = string
    notification_channels = list(string)
  })
  default = null
}

variable "azure" {
  description = "AKS: Azure Monitor metric alerts on the cluster and a log alert on Container Insights, or null."
  type = object({
    resource_group_name = string
    location            = string
    cluster_id          = string
    workspace_id        = string
    email               = string
  })
  default = null
}

variable "aws" {
  description = "EKS: CloudWatch alarms on Container Insights (the amazon-cloudwatch-observability add-on), or null."
  type = object({
    email = string
  })
  default = null
}
