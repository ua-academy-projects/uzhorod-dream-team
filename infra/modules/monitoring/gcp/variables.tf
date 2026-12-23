variable "config" {
  type = object({
    project = object({
      id          = string
      name_prefix = string
    })
    app = object({
      POSTGRES_BACKEND = string
    })
    monitoring = object({
      ops_agent           = bool
      notification_emails = list(string)
      alerts = map(object({
        enabled    = bool
        threshold  = optional(number)
        duration_s = number
      }))
    })
  })
}

variable "vm_monitoring" {
  type = bool
}

variable "cluster" {
  type = object({
    cloud               = string
    name                = string
    id                  = optional(string)
    workspace_id        = optional(string)
    resource_group_name = optional(string)
    location            = optional(string)
  })
  default = null
}
