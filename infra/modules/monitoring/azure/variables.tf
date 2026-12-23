variable "config" {
  type = object({
    project = object({
      name_prefix = string
    })
    monitoring = object({
      notification_emails = list(string)
      alerts = map(object({
        enabled    = bool
        threshold  = optional(number)
        duration_s = number
      }))
    })
  })
}

variable "cluster" {
  type = object({
    cloud               = string
    name                = string
    id                  = string
    workspace_id        = string
    resource_group_name = string
    location            = string
  })
}
