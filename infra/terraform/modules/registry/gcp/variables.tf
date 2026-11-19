variable "cfg" {
  type = object({
    registry = object({
      name        = optional(string, "kyiv-air")
      description = optional(string, "Kyiv Air container images")
    })
    region = string
    mappings = object({
      gcp = object({
        regions = map(string)
      })
    })
    gcp = object({
      project_id = string
    })
  })
}

variable "readers" {
  type        = map(object({ email = string }))
  description = "Stable names mapped to IAM members allowed to pull images."
  default     = {}
}

variable "writers" {
  type        = map(object({ email = string }))
  description = "Stable names mapped to IAM members allowed to push images."
  default     = {}
}
