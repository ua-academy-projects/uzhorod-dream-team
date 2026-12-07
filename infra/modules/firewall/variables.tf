variable "config" {
  type = object({
    project = object({
      name_prefix = string
    })
    access = object({
      admin_cidrs = list(string)
      ssh_port    = optional(number, 22)
    })
  })
}

variable "network_id" {
  type = string
}
