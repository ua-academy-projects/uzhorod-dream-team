variable "gcp" {
  description = "Cloud Monitoring dashboard, alerts and uptime check, or null."
  type = object({
    config                 = any # checked by ./gcp
    monitoring             = any # monitoring.json, checked by ./gcp
    instance_ids           = map(string)
    service_account_emails = map(string)
    public_ips             = map(string)
    uptime_host            = optional(string)
  })
  default = null
}

variable "aws" {
  description = "CloudWatch alarms, or null."
  type = object({
    name          = string
    instance_ids  = map(string)
    email         = string
    cpu_threshold = number
  })
  default = null
}
