variable "gcp_config" {
  description = "Cloud DNS settings, or null to skip GCP records."
  type        = any
  default     = null
}
variable "aws_config" {
  description = "Route 53 settings, or null to skip AWS records."
  type        = any
  default     = null
}
variable "gcp_private_ips" {
  description = "Private IPs of GCP VMs keyed by VM resource key."
  type        = map(string)
}
variable "gcp_public_ips" {
  description = "Public IPs of GCP VMs keyed by VM resource key."
  type        = map(string)
}
variable "aws_private_ips" {
  description = "Private IPs of AWS VMs keyed by VM resource key."
  type        = map(string)
}
variable "aws_public_ips" {
  description = "Public IPs of AWS VMs keyed by VM resource key."
  type        = map(string)
}
