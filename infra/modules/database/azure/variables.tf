variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, database (managed.version, password_version), app.db_name and app.db_user (the server's admin login: the app connects as it)"
  type = object({
    prefix = string
    database = object({
      password_version = number
      managed          = object({ version = string })
    })
    app = object({ db_name = string, db_user = string })
  })
}

variable "resource_group" {
  description = "The resource group (modules/network)"
  type        = string
}

variable "location" {
  description = "The Azure region (modules/network)"
  type        = string
}

variable "zone" {
  description = "The Azure zone, e.g. 1"
  type        = string
}

variable "network_id" {
  description = "The VNet: its VMs find the server through the private DNS zone linked to it"
  type        = string
}

variable "subnet_id" {
  description = "The subnet delegated to PostgreSQL (modules/network)"
  type        = string
}

variable "size" {
  description = "The server's SKU, e.g. B_Standard_B1ms"
  type        = string
}

variable "password" {
  description = "The app user's password, the same as in the secret db-password; never in the state"
  type        = string
  ephemeral   = true
}
