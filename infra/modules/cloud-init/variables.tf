variable "config" {
  type = object({
    vms = map(object({
      role = optional(string, "server")
    }))
    access = object({
      admin_cidrs    = list(string)
      ssh_public_key = string
      ssh_port       = optional(number, 22)
    })
    k3s = object({
      api_ip = string
    })
  })
}

variable "ips" {
  type = map(string)
}
