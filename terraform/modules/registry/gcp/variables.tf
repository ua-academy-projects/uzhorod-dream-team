variable "config" {
  description = "Shared configuration; this module selects its own settings."
  type = object({
    project_id = string
    region     = string
    registry   = object({ repository_id = string })
  })
}
variable "service_account_emails" {
  description = "Service accounts keyed by service that may pull images."
  type        = map(string)
}
variable "publishers" {
  description = "IAM principals allowed to push images."
  type        = set(string)
}

variable "services" {
  description = "Services with an application image; each one's service account may pull from the repository."
  type        = set(string)
}
