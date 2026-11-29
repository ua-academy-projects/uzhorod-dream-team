variable "cfg" {
  type = object({
    name_prefix = string
    region      = string
    zone        = string
    mappings = object({
      gcp = object({
        regions        = map(string)
        zones          = map(string)
        sql_sizes      = map(string)
        sql_disk_types = map(string)
      })
    })
    gcp = object({ project_id = string })
    vm = object({
      defaults = object({
        subnet = string
        gcp    = optional(object({ subnet = optional(string) }), {})
      })
    })
    database = object({
      name           = string
      migration_user = optional(string, "kyiv_air_migrate")
    })
    modes = object({ postgres_only = bool })
    managed_sql = object({
      version               = optional(string, "16")
      size                  = optional(string, "micro")
      disk_type             = optional(string, "ssd")
      disk_size_gb          = optional(number, 10)
      max_disk_size_gb      = optional(number, 100)
      high_availability     = optional(bool, false)
      subnet                = optional(string)
      deletion_protection   = optional(bool, true)
      backup_start_time     = optional(string, "03:00")
      backup_retention_days = optional(number, 7)
      secrets               = object({ migration_password = string })
      gcp = optional(object({
        edition = optional(string, "ENTERPRISE")
      }), {})
    })
  })
}

variable "network" {
  type = object({ network_id = string, subnet_ids = map(string) })
}

variable "secrets" {
  type = map(object({
    secret_id = string
    version   = string
  }))
}

variable "revisions" {
  type    = map(number)
  default = {}
}

variable "service_accounts" {
  type        = map(object({ email = string }))
  description = "VM service accounts granted Cloud SQL client access"
  default     = {}
}
