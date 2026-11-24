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

variable "gcp_network_id" {
  type    = string
  default = null
}

variable "aws_vpc_id" {
  type    = string
  default = null
}

variable "aws_instances" {
  description = "AWS VM map; rules are limited to endpoints present here."
  type        = any
  default     = {}
}

variable "aws_rules" {
  type    = map(object({ source = string, target = string, port = number }))
  default = {}
}
