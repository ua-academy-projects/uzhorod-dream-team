variable "cfg" {
  type = object({
    provider = string
    aws = object({
      role_path = string
    })
    vm = object({
      instances = map(object({
        provider       = optional(string)
        needs_registry = optional(bool, false)
        secrets        = optional(list(string), [])
      }))
    })
  })
  description = "Deployment config"
}
