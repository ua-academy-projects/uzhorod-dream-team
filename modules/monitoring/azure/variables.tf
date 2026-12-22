variable "name" {
  type = string
}

variable "resource_group_name" {
  description = "<name>-rg of the network module"
  type        = string
}

variable "location" {
  description = "Region of the resource group and the cluster"
  type        = string
}

variable "cluster" {
  description = "The AKS cluster: { id, name } (null without one: then nothing is created)"
  type        = object({ id = string, name = string })
  default     = null
}

variable "container_metrics" {
  description = "config.json monitoring.cloud.container_metrics with an AKS cluster: managed Prometheus"
  type        = bool
  default     = false
}

variable "dashboard" {
  description = "config.json monitoring.cloud.dashboards with an AKS cluster: our dashboard of the cluster"
  type        = bool
  default     = false
}
