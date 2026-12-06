variable "cfg" {
  type        = any
  description = "Deployment config"

  validation {
    condition     = length(try(var.cfg.load_balancers, {})) == 0 || var.cfg.provider == "gcp"
    error_message = "Load balancers are only implemented for GCP; set provider to gcp or remove load_balancers."
  }
}

variable "topology" {
  type = object({
    vm_names = object({ gcp = list(string), aws = list(string) })
  })
  description = "Outputs of the topology module"
}

variable "network" {
  type        = any
  description = "Outputs of the network module"
}

variable "vms" {
  type        = any
  description = "VM instances by name, from the vm module"
}
