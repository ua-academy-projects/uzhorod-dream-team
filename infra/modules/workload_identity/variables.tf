variable "config" {
  type = object({
    project = object({
      id          = string
      name_prefix = string
    })
  })

  validation {
    condition     = length("${var.config.project.name_prefix}-wl-cloudflared") <= 30
    error_message = "Workload service account IDs <name_prefix>-wl-<name> must be at most 30 characters; shorten project.name_prefix to 15 characters or less."
  }
}

variable "issuer" {
  type    = string
  default = null
}

variable "registry_pull" {
  type    = bool
  default = false
}

variable "cluster_oidc" {
  type    = bool
  default = false
}
