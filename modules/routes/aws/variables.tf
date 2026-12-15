variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "internet_gateway_id" {
  type = string
}

variable "public_subnet_ids" {
  description = "Zone => id of the public subnet"
  type        = map(string)
}

variable "private_subnet_ids" {
  description = "Zone => id of the private subnet"
  type        = map(string)
}

variable "forward_cidrs" {
  description = "CIDRs the private subnets send to the bastion (a database in another cloud); empty: none"
  type        = list(string)
  default     = []
}

variable "forward_nic_id" {
  description = "Network interface of the bastion of this VPC (with forward_cidrs)"
  type        = string
  default     = null
}
