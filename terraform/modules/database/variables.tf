variable "gcp" {
  description = "Cloud SQL settings, or null when GCP has no managed database."
  type = object({
    config                 = any # checked by ./gcp
    network_id             = string
    service_account_emails = map(string)
    client_services        = set(string)
  })
  default = null
}

variable "aws" {
  description = "RDS settings, or null when AWS has no managed database."
  type = object({
    name              = string
    database_name     = string
    subnet_ids        = list(string)
    security_group_id = string
    size              = optional(string, "micro")
    allocated_storage = optional(number)
    port              = number
  })
  default = null
}
