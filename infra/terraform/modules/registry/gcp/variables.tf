variable "cfg" {
  type = object({
    name_prefix = string
    registry = object({
      description = optional(string, "Kyiv Air container images")
    })
    region = string
    mappings = object({
      gcp = object({
        regions = map(object({ name = string, zones = map(string) }))
      })
    })
    gcp = object({
      project_id = string
    })
  })
}

variable "identities" {
  type        = map(object({ email = string }))
  description = "VM service accounts, by VM name. Each may pull every image."
}
