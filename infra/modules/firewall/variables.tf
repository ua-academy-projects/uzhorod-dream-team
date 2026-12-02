variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, clouds.<cloud>.network.subnet_cidr, network.internal_ports, ssh.bastion_port, database.type and vms.instances (cloud, k3s)"
  type = object({
    prefix        = string
    default_cloud = string
    clouds        = any
    network       = object({ internal_ports = list(string) })
    ssh           = object({ bastion_port = number })
    database      = object({ type = string })
    vms = object({
      instances = map(object({
        cloud = optional(string)
        k3s   = optional(string)
      }))
    })
  })

  validation {
    condition     = var.config.ssh.bastion_port != 22
    error_message = "config.json: ssh.bastion_port must not be 22 (the bastion's SSH is moved off the default port)."
  }
}

variable "networks" {
  description = "cloud => its network (modules/network by_cloud): the rules are written into each"
  type        = any
}

variable "ssh_allowed_cidrs" {
  description = "Who may SSH to the bastion"
  type        = list(string)

  validation {
    condition     = length(var.ssh_allowed_cidrs) > 0 && !contains(var.ssh_allowed_cidrs, "0.0.0.0/0")
    error_message = "ssh_allowed_cidrs: list your own address(es), never 0.0.0.0/0."
  }
}
