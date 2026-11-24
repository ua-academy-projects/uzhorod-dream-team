variable "config_file" {
  description = "Combined application and infrastructure JSON, absolute or relative to this root module."
  type        = string
  default     = "../config/config.json"
  nullable    = false
}

variable "monitoring_file" {
  description = "Monitoring settings JSON, absolute or relative to this root module."
  type        = string
  default     = "../monitoring.json"
  nullable    = false
}

variable "expected_account_id" {
  description = "Optional AWS account guard. Set explicitly before a live plan."
  type        = string
  default     = null
}

variable "iap_members" {
  description = "Explicit operators allowed to tunnel to the GCP bastion."
  type        = set(string)
  default     = []
}

variable "image_publishers" {
  type    = set(string)
  default = []
}
