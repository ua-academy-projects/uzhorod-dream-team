variable "cfg" {
  type = object({
    name_prefix = string
    region      = string
    zone        = string
    mappings = object({
      gcp = object({
        regions = map(object({ name = string, zones = map(string) }))
      })
    })
    gcp = object({
      project_id   = string
      network_tier = optional(string, "STANDARD")
    })
    vm = object({
      defaults = object({
        subnet = string
        gcp    = optional(object({ subnet = optional(string) }), {})
      })
    })
    load_balancers = map(object({
      scheme        = string
      target_groups = set(string)
      ports         = set(number)
      private_ip    = optional(string)
      subnet        = optional(string)
      health_check = optional(object({
        protocol = optional(string, "tcp")
        port     = optional(number)
        path     = optional(string, "/")
      }), {})
    }))
  })
  description = "Deployment config"

  validation {
    condition     = alltrue([for lb in values(var.cfg.load_balancers) : contains(["external", "internal"], lb.scheme)])
    error_message = "Load balancer scheme must be external or internal."
  }

  validation {
    condition     = alltrue([for lb in values(var.cfg.load_balancers) : contains(["tcp", "http", "https"], lb.health_check.protocol)])
    error_message = "Load balancer health_check.protocol must be tcp, http or https."
  }
}

variable "vms" {
  type = map(object({
    self_link = string
    groups    = set(string)
  }))
  description = "This cloud's VMs by name: instance self link and groups"
}

variable "network" {
  type = object({
    network_id = string
    subnet_ids = map(string)
  })
  description = "Network outputs"
}
