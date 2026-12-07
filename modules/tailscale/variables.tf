variable "name" {
  type = string
}

variable "tag" {
  description = "Tag of the bastions (config.json tailscale.tag), for example tag:router"
  type        = string
}

variable "routes" {
  description = "CIDRs the bastions advertise (providers.<cloud>.cidr); approved automatically"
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
