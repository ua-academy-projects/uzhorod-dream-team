variable "name" {
  type = string
}

variable "tag" {
  description = "Tag of the bastions (config.json tailscale.tag), for example tag:router"
  type        = string
}

variable "routes" {
  description = "CIDRs the bastions advertise (providers.<cloud>.cidr, the Cloud SQL range); approved automatically"
  type        = list(string)
}

variable "manage_acl" {
  description = "Write the policy file of the tailnet (replaces it)"
  type        = bool
}

variable "expiry_days" {
  description = "Lifetime of the auth key"
  type        = number
}

variable "subnet_grants" {
  description = "Grants between the routes of the bastions ({ src, dst, ip }), for traffic from one VPC to another through the tailnet"
  type = list(object({
    src = list(string)
    dst = list(string)
    ip  = list(string)
  }))
  default = []
}
