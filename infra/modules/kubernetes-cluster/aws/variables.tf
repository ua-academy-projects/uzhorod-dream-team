variable "cluster" {
  description = "The managed cluster from modules/vm-config (kubernetes block, words translated)."
  type = object({
    name         = string
    version      = string
    service_cidr = string
    node_pools = map(object({
      machine_type = string
      count        = number
      disk         = object({ size_gb = number })
    }))
  })
}

variable "subnet_ids" {
  description = "Private subnets of the nodes and the API endpoint (at least two availability zones)."
  type        = list(string)
}

variable "bastion" {
  description = "The bastion's security group: the only source allowed to the private API. enabled must be known at plan time."
  type = object({
    enabled           = bool
    security_group_id = string
  })
}
