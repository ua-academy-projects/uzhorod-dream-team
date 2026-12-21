variable "cluster" {
  description = "The managed cluster from modules/vm-config (kubernetes block, words translated)."
  type = object({
    name         = string
    version      = string
    pod_cidr     = string
    service_cidr = string
    maintenance_window = optional(object({
      days           = list(string)
      start_utc      = string
      duration_hours = number
    }))
    node_pools = map(object({
      machine_type = string
      count        = number
      system       = bool
      zones        = optional(list(string))
      disk         = object({ size_gb = number })
    }))
  })
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group of the deployment."
  type        = string
}

variable "subnet_id" {
  description = "AKS node subnet."
  type        = string
}

variable "registry_id" {
  description = "Azure Container Registry the nodes pull from (it exists whenever Azure is in use)."
  type        = string
}

variable "log_retention_days" {
  description = "How long Log Analytics keeps the cluster's logs and metrics."
  type        = number
  default     = 30
}

variable "log_daily_quota_gb" {
  description = "Daily ingestion cap of the Log Analytics workspace (-1 = none); keeps a trial subscription safe."
  type        = number
  default     = 0.5
}
