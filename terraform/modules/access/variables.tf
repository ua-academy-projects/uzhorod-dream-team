variable "gcp" {
  description = "IAP tunnel access to the GCP bastion, or null."
  type = object({
    project_id   = string
    zone         = string
    bastion_name = string
    ssh_port     = number
    members      = set(string)
  })
  default = null
}

variable "aws" {
  description = "Instance profiles of the AWS VMs, or null."
  type = object({
    name            = string
    services        = set(string)
    secret_arns     = map(string)
    repository_arns = map(string)
  })
  default = null
}
