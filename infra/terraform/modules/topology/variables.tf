variable "cfg" {
  type = object({
    provider = string
    vm = object({
      instances = map(object({
        provider = optional(string)
      }))
    })
    modes = object({
      postgres_only = bool
      managed_sql   = bool
    })
    managed_sql = optional(object({
      provider = optional(string)
    }), {})
  })
  description = "Deployment config"
}
