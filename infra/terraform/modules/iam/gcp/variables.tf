variable "cfg" {
  type = object({
    name_prefix = string
    provider    = string
    vm = object({
      instances = map(object({
        provider        = optional(string)
        registry_images = optional(list(string), [])
        secrets         = optional(list(string), [])
      }))
    })
  })
  description = "Deployment config"
}
