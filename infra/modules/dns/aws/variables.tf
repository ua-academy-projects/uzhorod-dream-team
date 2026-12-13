variable "config" {
  description = "Route 53 settings from clouds.aws.dns."
  type = object({
    hosted_zone_id = string
    records = map(object({
      name   = string
      role   = string
      source = string
      ttl    = number
    }))
  })
  validation {
    condition     = alltrue([for record in values(var.config.records) : contains(["private_ip", "public_ip"], record.source) && record.ttl >= 1])
    error_message = "DNS records must select private_ip or public_ip and use a positive TTL."
  }
}
variable "private_ips" {
  description = "Private IPs keyed by VM resource key, for private records."
  type        = map(string)
}
variable "public_ips" {
  description = "Public IPs keyed by VM resource key, for public records."
  type        = map(string)
}
