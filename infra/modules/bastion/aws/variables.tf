variable "name_prefix" {
  type = string
}

variable "region" {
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
}

variable "user_data" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "route_table_id" {
  type = string
}

variable "routed_cidrs" {
  type = list(string)
}

variable "security_group_ids" {
  type = list(string)
}

variable "parameter" {
  type = string
}
