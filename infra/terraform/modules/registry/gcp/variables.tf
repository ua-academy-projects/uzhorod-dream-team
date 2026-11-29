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

variable "vm_images" {
  type        = map(set(string))
  description = "Images each VM may pull, by VM name"
}

variable "identities" {
  type        = map(object({ email = string }))
  description = "VM service accounts used to grant pull access"
}
