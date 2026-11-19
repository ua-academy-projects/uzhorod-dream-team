variable "cfg" {
  type        = any
  description = "Deployment config"
}

variable "alert_email" {
  type        = string
  description = "Email address that receives alert notifications"
  sensitive   = true
  default     = null
}

variable "identities" {
  type        = any
  description = "Workload identities by VM name, from the iam module"
  default     = {}
}
