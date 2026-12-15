variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "network" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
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
