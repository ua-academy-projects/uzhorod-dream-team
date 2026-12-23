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
    cloud          = string
    name           = string
    region         = string
    log_group_name = string
  })
}
