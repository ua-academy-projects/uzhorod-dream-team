variable "gcp" {
  description = "Artifact Registry settings, or null."
  type = object({
    config                 = any # checked by ./gcp
    service_account_emails = map(string)
    services               = set(string)
    publishers             = set(string)
  })
  default = null
}

variable "aws" {
  description = "ECR settings, or null."
  type = object({
    name     = string
    services = set(string)
  })
  default = null
}
