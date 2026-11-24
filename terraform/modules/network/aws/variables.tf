variable "name" { type = string }
variable "vpc_cidr" { type = string }
variable "public_subnets" { type = map(object({ cidr = string, zone = string })) }
variable "private_subnets" { type = map(object({ cidr = string, zone = string })) }
variable "nat_subnet" { type = string }
