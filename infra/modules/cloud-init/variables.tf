variable "config" {
  type = object({
    project = object({
      id          = string
      name_prefix = string
    })
    access = object({
      admin_cidrs    = list(string)
      ssh_public_key = string
      ssh_port       = optional(number, 22)
    })
    tailscale = object({
      tag           = string
      udp_port      = optional(number, 41641)
      gcp_secret    = optional(string, "TAILSCALE_AUTH_KEY")
      aws_parameter = optional(string, "/iss/tailscale-auth-key")
      azure_secret  = optional(string, "tailscale-auth-key")
    })
  })
}

variable "vm_specs" {
  type = map(object({
    cloud = string
    role  = string
    ip    = string
  }))
}

variable "bastion_specs" {
  type = map(object({
    ip  = string
    ssh = bool
  }))
}

variable "locations" {
  type = map(object({
    region = string
    zone   = string
  }))
}

variable "registry_auth" {
  type    = map(string)
  default = {}
}

variable "azure_vault" {
  type    = string
  default = null
}

variable "azure_client_id" {
  type    = string
  default = null
}

variable "routes" {
  type    = map(list(string))
  default = {}
}
