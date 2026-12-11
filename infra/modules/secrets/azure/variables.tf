variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "secrets" {
  description = "The secrets to make in Azure, by their config.json names (e.g. db-password); \"unset\" until the secrets playbook fills them"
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
