variable "cfg" {
  type = object({
    name_prefix = string
    zone        = string
    mappings = object({
      aws = object({
        zones     = map(string)
        sql_sizes = map(string)
      })
    })
    vm = object({
      instances = map(object({ private_ip = string }))
    })
    database = object({ name = string })
    modes    = object({ postgres_only = bool })
    managed_sql = object({
      size                  = optional(string, "micro")
      disk_size_gb          = optional(number, 10)
      deletion_protection   = optional(bool, true)
      backup_retention_days = optional(number, 7)
      secrets               = object({ migration_password = string })
      aws                   = object({ subnets = list(string) })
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
