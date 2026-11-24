variable "gcp_config" {
  description = "Resolved GCP configuration, or null when GCP is unused."
  type        = any
  default     = null
}

variable "aws_config" {
  description = "Resolved AWS configuration, or null when AWS is unused."
  type        = any
  default     = null
}
