variable "config" {
  type = any
}

variable "vm_monitoring" {
  type = bool
}

variable "cluster" {
  type = object({
    cloud               = string
    name                = string
    id                  = optional(string)
    workspace_id        = optional(string)
    resource_group_name = optional(string)
    location            = optional(string)
    region              = optional(string)
    log_group_name      = optional(string)
  })
  default = null
}
