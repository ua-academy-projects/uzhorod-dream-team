variable "gcp" {
  description = "GCP Secret Manager settings, or null when GCP holds no application secrets."
  type = object({
    config = any # checked by ./gcp
  })
  default = null
}

variable "aws" {
  description = "AWS Secrets Manager settings, or null when AWS holds no application secrets."
  type = object({
    name     = string
    services = set(string)
  })
  default = null
}

variable "azure" {
  description = "Azure placement and naming, or null."
  type = object({
    name                = string
    suffix              = string
    location            = string
    resource_group_name = string
  })
  default = null
}
