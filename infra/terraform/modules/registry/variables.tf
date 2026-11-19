variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "readers" {
  type        = any
  description = "Identities allowed to pull images"
  default     = {}
}

variable "writers" {
  type        = any
  description = "Identities allowed to push images"
  default     = {}
}
