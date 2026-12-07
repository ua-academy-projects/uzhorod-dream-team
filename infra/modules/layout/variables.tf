variable "config" {
  type = object({
    vms = map(object({
      role         = optional(string, "server")
      machine_type = optional(string)
    }))
    vm_defaults = object({
      machine_type = string
    })
    public = optional(object({
      enabled = bool
    }), { enabled = false })
  })

  validation {
    condition     = length([for v in values(var.config.vms) : v if v.role == "bastion"]) == 1
    error_message = "Exactly one VM in vms must have role: bastion."
  }

  validation {
    condition     = length([for v in values(var.config.vms) : v if v.role == "server"]) >= 3 && length([for v in values(var.config.vms) : v if v.role == "server"]) % 2 == 1
    error_message = "k3s needs an odd number of servers, at least 3, for the etcd quorum."
  }

  validation {
    condition = alltrue([
      for k, v in var.config.vms : !contains(["e2-micro", "f1-micro", "g1-small"], coalesce(v.machine_type, var.config.vm_defaults.machine_type))
      if v.role != "bastion"
    ])
    error_message = "A k3s server or agent needs at least 2 GB of memory; set machine_type of every server and agent to e2-medium or larger."
  }

  validation {
    condition     = !var.config.public.enabled || length([for v in values(var.config.vms) : v if v.role == "agent"]) > 0
    error_message = "public.enabled needs at least one agent; the load balancer sends port 443 only to agents."
  }
}
