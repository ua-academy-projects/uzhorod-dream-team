variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "identities" {
  type        = object({ gcp = any, aws = any })
  description = "Workload identities by provider and VM name, from the iam module"
}

variable "network" {
  type        = any
  description = "Outputs of the network module"
}

variable "tailscale" {
  type = object({
    auth_keys = map(string)
  })
  sensitive   = true
  description = "Outputs of the tailscale module"
}

variable "topology" {
  type = object({
    active_clouds = list(string)
    vm_names      = object({ gcp = list(string), aws = list(string) })
  })
  description = "Outputs of the topology module"
}
