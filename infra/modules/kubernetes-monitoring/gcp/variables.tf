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
}

variable "gcp" {
  description = "Project and notification channels of the alerts."
  type = object({
    project_id            = string
    notification_channels = list(string)
  })
}
