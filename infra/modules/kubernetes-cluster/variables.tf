variable "gcp" {
  description = "GKE settings, or null."
  type = object({
    cluster     = any # checked by ./gcp
    project_id  = string
    zone        = string
    network_id  = string
    subnet_id   = string
    subnet_cidr = string
    range_names = object({ pods = string, services = string })
    repository  = object({ location = string, name = string })
    secret_ids  = map(string)
  })
  default = null
}

variable "azure" {
  description = "AKS settings, or null."
  type = object({
    cluster             = any # checked by ./azure
    location            = string
    resource_group_name = string
    subnet_id           = string
    registry_id         = string
  })
  default = null
}

variable "aws" {
  description = "EKS settings, or null."
  type = object({
    cluster    = any # checked by ./aws
    subnet_ids = list(string)
    bastion    = object({ enabled = bool, security_group_id = string })
  })
  default = null
}
