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

variable "azure_admin_cidrs" {
  description = "Operator addresses (CIDR) allowed to SSH to the Azure bastion; empty = none."
  type        = list(string)
  default     = []
}

variable "azure_admin_user" {
  description = "Login user created on the Azure VMs."
  type        = string
  default     = "datamonitor"
}

variable "azure_ssh_public_key_file" {
  description = "Operator SSH public key installed on the Azure VMs."
  type        = string
  default     = "~/.ssh/google_compute_engine.pub"
}
