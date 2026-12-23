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
  description = "GKE (true): its nodes and the events of Kubernetes. k3s (false): the Ops Agent on the VMs, the k3s log in syslog"
  type        = bool
}

variable "database" {
  description = "The database is Cloud SQL in this cloud (its charts are on the dashboard)"
  type        = bool
}
