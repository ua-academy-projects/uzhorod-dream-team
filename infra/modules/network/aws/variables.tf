variable "name" {
  description = "Name prefix for network resources."
  type        = string
}
variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string
}
variable "public_subnets" {
  description = "Public subnets keyed by name: CIDR and availability zone."
  type        = map(object({ cidr = string, zone = string }))
}
variable "private_subnets" {
  description = "Private subnets keyed by name: CIDR and availability zone."
  type        = map(object({ cidr = string, zone = string }))
}
variable "nat_subnet" {
  description = "Public subnet that hosts the NAT gateway."
  type        = string
}
