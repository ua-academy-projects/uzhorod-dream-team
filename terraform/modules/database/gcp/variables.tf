variable "config" {
  description = "Shared configuration; this module selects its own settings."
  type = object({
    project_id = string
    region     = string
    zone       = string
    database   = object({ provider = string, name = string })
    cloud_sql = optional(object({
      managed = optional(bool, false)

      instance_name    = optional(string)
      database_version = optional(string)
      # Defaults to the cloud region and zone.
      region = optional(string)
      zone   = optional(string)
      # Cloud-neutral size word, translated by var.sizes.
      size = optional(string)
      # Development defaults: smallest zonal instance on HDD, private IP only, no backups.
      edition                     = optional(string, "ENTERPRISE")
      public_ip                   = optional(bool, false)
      deletion_protection         = optional(bool)
      disk_size_gb                = optional(number)
      disk_type                   = optional(string, "PD_HDD")
      disk_autoresize             = optional(bool, false)
      availability_type           = optional(string, "ZONAL")
      data_cache_enabled          = optional(bool, false)
      enable_dataplex_integration = optional(bool, false)
      # IAM database authentication is required: the module creates IAM users.
      database_flags = optional(map(string), { "cloudsql.iam_authentication" = "on" })
      backup = optional(object({
        enabled                        = optional(bool, false)
        point_in_time_recovery_enabled = optional(bool, false)
        start_time                     = optional(string, "10:00")
        transaction_log_retention_days = optional(number, 7)
        retained_backups               = optional(number, 15)
      }), {})
      private_service_access = optional(object({
        ranges         = map(object({ address = string, prefix_length = number }))
        peering_ranges = list(string)
      }))
    }))
  })
  validation {
    condition = !try(var.config.cloud_sql.managed, false) || try(
      alltrue([for key, value in var.config.cloud_sql : value != null if !contains(["region", "zone"], key)]), false
    )
    error_message = "Managed Cloud SQL requires complete instance, backup and private service access settings."
  }
  validation {
    condition = !try(var.config.cloud_sql.managed, false) || try(
      startswith(coalesce(var.config.cloud_sql.zone, var.config.zone), "${coalesce(var.config.cloud_sql.region, var.config.region)}-") &&
      contains(["ZONAL", "REGIONAL"], var.config.cloud_sql.availability_type), false
    )
    error_message = "Managed Cloud SQL requires a zone in its region and ZONAL or REGIONAL availability."
  }
  validation {
    condition     = !try(var.config.cloud_sql.managed, false) || contains(["micro", "small", "medium"], try(var.config.cloud_sql.size, ""))
    error_message = "Cloud SQL size must be micro, small or medium."
  }
  validation {
    condition = !try(var.config.cloud_sql.managed, false) || try(
      !var.config.cloud_sql.backup.point_in_time_recovery_enabled || var.config.cloud_sql.backup.enabled, false
    )
    error_message = "Cloud SQL point-in-time recovery requires backups to be enabled."
  }
  validation {
    condition = !try(var.config.cloud_sql.managed, false) || try(
      length(var.config.cloud_sql.private_service_access.peering_ranges) > 0 &&
      alltrue([for name in var.config.cloud_sql.private_service_access.peering_ranges : contains(keys(var.config.cloud_sql.private_service_access.ranges), name)]), false
    )
    error_message = "Cloud SQL peering_ranges must reference at least one declared private service access range."
  }
}
variable "network_id" {
  description = "VPC network peered with Cloud SQL private services access."
  type        = string
}
variable "service_account_emails" {
  description = "Service accounts keyed by service that need the Cloud SQL client role."
  type        = map(string)
}

variable "client_services" {
  description = "Services that connect to Cloud SQL and get the Cloud SQL client role."
  type        = set(string)
}

variable "sizes" {
  description = "Cloud SQL tier for each cloud-neutral database size word."
  type        = map(string)
  default = {
    micro  = "db-f1-micro"
    small  = "db-g1-small"
    medium = "db-custom-2-7680"
  }
}
