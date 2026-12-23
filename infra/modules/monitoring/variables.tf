variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, vms.instances, kubernetes.managed, database.type and monitoring: the Kubernetes nodes (CPU, RAM, disk) and pods, k3s or managed, in the cloud's own monitoring (GCP, AWS, Azure)"
  type = object({
    prefix        = string
    default_cloud = string
    vms = object({
      instances = map(object({
        cloud      = optional(string)
        kubernetes = optional(string)
      }))
    })
    kubernetes = optional(object({ managed = bool }))
    database   = object({ type = string })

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

  validation {
    condition     = alltrue([for alert in values(var.config.monitoring.alerts) : contains(["CRITICAL", "ERROR", "WARNING"], alert.severity)])
    error_message = "config.json: monitoring.alerts: severity is one of CRITICAL, ERROR, WARNING."
  }

  validation {
    condition = alltrue([for alert in values(var.config.monitoring.alerts) : contains([5, 15, 30], alert.minutes)]) || !anytrue([
      for vm in values(var.config.vms.instances) : coalesce(vm.cloud, var.config.default_cloud) == "azure" if vm.kubernetes != null
    ])
    error_message = "config.json: monitoring.alerts: with Kubernetes in Azure, minutes is 5, 15 or 30."
  }
}

variable "azure" {
  description = "What the Azure monitoring is built on: the resource group, the VMs (for their agent), AKS and the database"
  type = object({
    resource_group = optional(string)
    location       = optional(string)
    vms            = map(object({ vm_id = string, identity_id = string }))
    cluster_id     = optional(string)
    workspace_id   = optional(string)
    database_id    = optional(string)
  })
}
