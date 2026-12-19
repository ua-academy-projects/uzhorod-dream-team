variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "cidr" {
  type = string
}

variable "subnets" {
  type = map(object({
    name = string, cidr = string
  }))
}

variable "managed" {
  description = "The managed cluster (AKS) is in this network"
  type        = bool
}
