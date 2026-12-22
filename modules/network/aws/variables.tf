variable "name" {
  type = string
}

variable "cidr" {
  description = "CIDR of the VPC (providers.aws.cidr)"
  type        = string
}

variable "zones" {
  description = "Availability zones (providers.aws.zones)"
  type        = list(string)
}

variable "subnets" {
  description = "Kind => { name, cidr }; every kind gets a subnet per zone"
  type        = map(object({ name = string, cidr = string }))
}

variable "managed" {
  description = "The managed cluster (EKS) is in this network"
  type        = bool
  default     = false
}
