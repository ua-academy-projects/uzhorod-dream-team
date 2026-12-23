variable "name_prefix" {
  type = string
}

variable "spec" {
  type = object({
    ip           = string
    machine_type = string
    image        = string
    disk_type    = string
    disk_gb      = number
  })

  validation {
    condition     = length(split(":", var.spec.image)) == 4
    error_message = "Azure images are publisher:offer:sku:version."
  }
}

variable "zone" {
  type = string
}

variable "user_data" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "route_table_name" {
  type = string
}

variable "routed_cidrs" {
  type = list(string)
}

variable "identity" {
  type = object({
    id           = string
    principal_id = string
    client_id    = string
  })
}

variable "admin_user" {
  type = string
}

variable "ssh_public_key" {
  type = string
}
