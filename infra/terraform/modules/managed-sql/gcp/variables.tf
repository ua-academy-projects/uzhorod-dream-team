variable "cfg" {
  type = object({
    region = string
    zone   = string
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
      name                = optional(string, "kyiv-air-postgres")
      size                = optional(string, "micro")
      disk_size_gb        = optional(number, 10)
      subnet              = optional(string)
      deletion_protection = optional(bool, true)
      secrets             = object({ migration_password = string })
    })
  })
}

variable "network" {
  type = object({ network_id = string, subnetwork_ids = map(string) })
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
