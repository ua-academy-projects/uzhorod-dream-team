variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "secrets" {
  description = "The secrets to make in Azure, by their config.json names (e.g. db-password); \"unset\" until the secrets playbook fills them, except db-password (Terraform)"
  type        = list(string)
}

variable "resource_group" {
  description = "The resource group (modules/network)"
  type        = string
}

variable "location" {
  description = "The Azure region (modules/network)"
  type        = string
}

variable "db_password" {
  description = "The value of the secret db-password (modules/secrets makes it); never in the state"
  type        = string
  ephemeral   = true
}

variable "db_password_version" {
  description = "database.password_version: a bigger number writes a new password"
  type        = number
}
