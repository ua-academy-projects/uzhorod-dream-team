variable "config" {
  type = object({
    project = object({
      id          = string
      name_prefix = string
    })
    monitoring = object({
      ops_agent = bool
    })
    tailscale = object({
      gcp_secret = optional(string, "TAILSCALE_AUTH_KEY")
    })
  })
}

variable "node_keys" {
  type = set(string)

  validation {
    condition     = alltrue([for k in var.node_keys : can(regex("^[a-z][a-z0-9-]*$", k))])
    error_message = "VM keys must start with a letter and use a-z, 0-9 and -."
  }

  validation {
    condition     = alltrue([for k in setunion(var.node_keys, ["gcp-jump"]) : can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", "${var.config.project.name_prefix}-${k}"))])
    error_message = "Service account IDs <name_prefix>-<key> (and <name_prefix>-gcp-jump) must be 6-30 characters of a-z, 0-9 and -, starting with a letter; shorten project.name_prefix or the VM key."
  }
}

variable "gcp_bastion" {
  type = bool
}

variable "gke_nodes" {
  type    = bool
  default = false
}
