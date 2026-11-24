variable "name" { type = string }
variable "services" { type = set(string) }
variable "secret_arns" { type = map(string) }
variable "repository_arns" { type = map(string) }
