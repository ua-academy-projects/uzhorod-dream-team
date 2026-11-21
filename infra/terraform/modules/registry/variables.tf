variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "readers" {
  type        = object({ gcp = any, aws = any })
  description = "Identities allowed to pull images, by provider and VM name"
}

variable "writers" {
  type        = any
  description = "Identities allowed to push images"
  default     = {}
}
