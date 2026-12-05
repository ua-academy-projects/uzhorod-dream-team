variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "topology" {
  type = object({
    vm_names = object({ gcp = list(string), aws = list(string) })
  })
  description = "Outputs of the topology module"
}
