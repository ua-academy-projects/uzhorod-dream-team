variable "config" {
  description = "infra/config.json as a whole; this module uses prefix and monitoring"
  type = object({
    prefix = string

    monitoring = object({
      email = string

      alerts = object({
        cpu_percent      = object({ severity = string, threshold = number, minutes = number })
        memory_percent   = object({ severity = string, threshold = number, minutes = number })
        disk_percent     = object({ severity = string, threshold = number, minutes = number })
        pods_not_running = object({ severity = string, minutes = number })
      })
    })
  })
}

variable "managed" {
  description = "AKS (true): Azure's metrics and Container Insights. k3s (false): the Azure Monitor Agent on the VMs"
  type        = bool
}

variable "database" {
  description = "The database is Azure's PostgreSQL (its charts are on the dashboard)"
  type        = bool
}

variable "resource_group" {
  type = string
}

variable "location" {
  type = string
}

variable "nodes" {
  description = "k3s VM => { vm_id, identity_id }; empty with AKS"
  type        = map(object({ vm_id = string, identity_id = string }))
}

variable "cluster_id" {
  description = "The AKS cluster (null with k3s)"
  type        = string
}

variable "workspace_id" {
  description = "The AKS cluster's Log Analytics workspace (null with k3s)"
  type        = string
}

variable "database_id" {
  description = "The managed PostgreSQL (null without one)"
  type        = string
}
