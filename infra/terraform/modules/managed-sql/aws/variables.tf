variable "cfg" {
  type = object({
    name_prefix = string
    region      = string
    zone        = string
    mappings = object({
      aws = object({
        regions        = map(object({ name = string, zones = map(string) }))
        sql_sizes      = map(string)
        sql_disk_types = map(string)
      })
    })
    vm = object({
      instances = map(object({ private_ip = string }))
    })
    database = object({
      name           = string
      migration_user = optional(string, "kyiv_air_migrate")
    })
    modes = object({ postgres_only = bool })
    managed_sql = object({
      version               = string
      size                  = optional(string, "micro")
      disk_type             = optional(string, "ssd")
      disk_size_gb          = optional(number, 10)
      max_disk_size_gb      = optional(number, 100)
      high_availability     = optional(bool, false)
      deletion_protection   = optional(bool, true)
      backup_start_time     = optional(string, "03:00")
      backup_retention_days = optional(number, 7)
      secrets               = object({ migration_password = string })
      aws = object({
        subnets        = list(string)
        final_snapshot = optional(bool, false)
      })
    })
  })
}

variable "network" {
  type = object({ network_id = string, subnet_ids = map(string) })
}

variable "secrets" {
  type = map(object({
    arn  = string
    name = string
  }))
}

variable "revisions" {
  type    = map(number)
  default = {}
}
