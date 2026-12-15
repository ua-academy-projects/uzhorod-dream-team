variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_ids" {
  description = "Subnets that go to the internet through the NAT gateway"
  type        = map(string)
}

variable "forward_cidrs" {
  description = "CIDRs the private subnet sends to the bastion (a database in another cloud); empty: none"
  type        = list(string)
  default     = []
}

variable "forward_ip" {
  description = "Private address of the bastion of this VPC (with forward_cidrs)"
  type        = string
  default     = null
}
