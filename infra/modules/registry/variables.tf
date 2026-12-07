variable "config" {
  type = object({
    project = object({
      id     = string
      region = string
    })
    registry = optional(object({
      repository    = optional(string, "iss")
      keep_versions = optional(number, 5)
    }), {})
  })
}

variable "readers" {
  type = map(string)
}
