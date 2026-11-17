variable "cfg" {
  type = object({
    mappings = object({
      gcp = object({
        sql_sizes = map(string)
      })
    })
    gcp      = object({ project_id = string, region = string, zone = string })
    database = object({ name = string })
    modes    = object({ postgres_only = bool })
    managed_sql = optional(object({
      name                = optional(string, "kyiv-air-postgres")
      size                = optional(string, "micro")
      disk_size_gb        = optional(number, 10)
      deletion_protection = optional(bool, true)
    }), {})
  })
}

variable "network" {
  type = object({ network_id = string, subnetwork_id = string })
}

variable "secrets" {
  type = object({
    secrets = map(object({
      secret_id = string
      version   = string
    }))
  })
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
