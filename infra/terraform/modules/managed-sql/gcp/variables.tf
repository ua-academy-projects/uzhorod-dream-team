variable "cfg" {
  type = object({
    name_prefix = string
    region      = string
    zone        = string
    mappings = object({
      gcp = object({
        regions   = map(string)
        zones     = map(string)
        sql_sizes = map(string)
      })
    })
    gcp = object({ project_id = string })
    vm = object({
      defaults = object({
        subnet = string
        gcp    = optional(object({ subnet = optional(string) }), {})
      })
    })
    database = object({ name = string })
    modes    = object({ postgres_only = bool })
    managed_sql = object({
      size                  = optional(string, "micro")
      disk_size_gb          = optional(number, 10)
      subnet                = optional(string)
      deletion_protection   = optional(bool, true)
      backup_retention_days = optional(number, 7)
      secrets               = object({ migration_password = string })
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
