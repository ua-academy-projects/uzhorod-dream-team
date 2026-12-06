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

variable "image_puller" {
  type        = object({ email = string })
  description = "Service account the k3s cluster pulls images with. It may pull every image."
}
