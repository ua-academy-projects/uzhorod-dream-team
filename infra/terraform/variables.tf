variable "config_path" {
  type        = string
  description = "Path to the unified JSON config"
  nullable    = false
}

variable "cloudflare_zone" {
  type        = string
  description = "Cloudflare Zone ID"
  sensitive   = true
  default     = null
}

variable "secret_payloads" {
  type        = map(string)
  description = "Map of secret names to their values. Only secrets being created or rotated need one; a missing value is stored as change_me, which Ansible rejects. Generate passwords with: openssl rand -hex 32"
  sensitive   = true
  ephemeral   = true
  default     = {}
}

variable "secret_revisions" {
  type        = map(string)
  description = "Map of secret variables to their version numbers"
  default     = {}
}

variable "alert_email" {
  type        = string
  description = "Email address for monitoring alerts. Set as TF_VAR_alert_email. Leave unset to create alerts without a notification channel."
  sensitive   = true
  default     = null
}
