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
