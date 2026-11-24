variable "name" { type = string }
variable "vpc_id" { type = string }
variable "services" { type = set(string) }
variable "rules" { type = map(object({ source = string, target = string, port = number })) }
variable "web_cidrs" { type = set(string) }
variable "web_ports" { type = set(number) }
