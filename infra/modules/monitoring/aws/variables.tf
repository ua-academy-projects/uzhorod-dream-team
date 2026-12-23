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
  description = "EKS (true): Container Insights (the add-on amazon-cloudwatch-observability). k3s (false): the CloudWatch agent on the VMs (Ansible role cloudwatch_agent)"
  type        = bool
}

variable "database" {
  description = "The database is RDS in this cloud (its charts are on the dashboard)"
  type        = bool
}
