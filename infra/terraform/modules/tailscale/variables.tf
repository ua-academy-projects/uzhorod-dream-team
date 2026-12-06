variable "cfg" {
  type        = any
  description = "Deployment config"

  validation {
    condition = alltrue([
      for lb in values(try(var.cfg.load_balancers, {})) :
      !try(lb.tailnet, false) || (lb.scheme == "internal" && try(lb.private_ip, null) != null)
    ])
    error_message = "Load balancers with tailnet access must be internal and set private_ip."
  }
}

variable "topology" {
  type = object({
    active_clouds = list(string)
  })
  description = "Outputs of the topology module"
}
