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
  type        = object({ gcp = any, aws = any })
  description = "Workload identities by provider and VM name, from the iam module. Only GCP is monitored for now."
}

variable "topology" {
  type = object({
    active_clouds = list(string)
  })
  description = "Outputs of the topology module"
}
