variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "topology" {
  type = object({
    active_clouds = list(string)
  })
  description = "Outputs of the topology module"
}
