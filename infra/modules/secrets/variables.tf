variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, vms.instances (cloud, secrets) and database (type, vm, password_version)"
  type = object({
    prefix        = string
    default_cloud = string
    vms = object({
      instances = map(object({
        cloud   = optional(string)
        secrets = optional(list(string), [])
      }))
    })
    database = object({
      type             = string
      vm               = string
      password_version = optional(number, 1)
    })
  })
}

variable "networks" {
  description = "cloud => its network (modules/network by_cloud): Azure keeps its secrets in the network's resource group"
  type        = any
}
