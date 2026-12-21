variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, vms.instances, kubernetes.managed and monitoring: the Kubernetes nodes (CPU, RAM, disk) and pods, k3s or managed, in the cloud's own monitoring (GCP for now)"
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
