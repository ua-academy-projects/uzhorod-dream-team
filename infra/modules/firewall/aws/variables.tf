variable "name" {
  description = "Name prefix for security groups."
  type        = string
}
variable "vpc_id" {
  description = "VPC the security groups belong to."
  type        = string
}
variable "vpc_cidr" {
  description = "VPC CIDR, used for rules that allow traffic from inside the VPC."
  type        = string
}
variable "services" {
  description = "Network groups that get a security group."
  type        = set(string)
}
variable "rules" {
  description = "Service-to-service rules keyed by name: source group, target group and TCP port."
  type        = map(object({ source = string, target = string, port = number, protocol = optional(string, "tcp") }))
}
variable "web_cidrs" {
  description = "CIDRs allowed to reach public web ports."
  type        = set(string)
}
variable "web_groups" {
  description = "Network groups that serve public HTTP/HTTPS."
  type        = set(string)
}
variable "web_ports" {
  description = "Public web ports (HTTP and HTTPS)."
  type        = set(number)
}
variable "peer_cidr" {
  description = "GCP subnet CIDR allowed in for intercloud traffic; null disables it."
  type        = string
  default     = null
}
variable "intercloud_ports" {
  description = "Application ports allowed from the peer cloud."
  type        = set(number)
  default     = []
}
variable "bastion_enabled" {
  description = "Create the bastion security group."
  type        = bool
  default     = false
}
