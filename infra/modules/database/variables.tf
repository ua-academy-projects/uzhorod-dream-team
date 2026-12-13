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

variable "azure" {
  description = "Azure PostgreSQL Flexible Server, or null."
  type = object({
    name                = string
    suffix              = string
    location            = string
    resource_group_name = string
    vnet_id             = string
    vnet_name           = string
    region              = string
    cidr                = string
    database_name       = string
    size                = optional(string, "micro")
    postgres_version    = optional(string, "18")
    storage_gb          = optional(number, 32)
    zone                = optional(string)
    key_vault_id        = string
    key_vault_writer    = string
  })
  default = null
}
