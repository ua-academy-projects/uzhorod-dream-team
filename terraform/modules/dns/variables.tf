variable "gcp_config" {
  type    = any
  default = null
}
variable "aws_config" {
  type    = any
  default = null
}
variable "gcp_private_ips" { type = map(string) }
variable "gcp_public_ips" { type = map(string) }
variable "aws_private_ips" { type = map(string) }
variable "aws_public_ips" { type = map(string) }
