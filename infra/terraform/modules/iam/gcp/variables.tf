variable "cfg" {
  type = object({
    name_prefix = string
    provider    = string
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
