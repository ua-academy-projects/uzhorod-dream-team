variable "zone" {
  description = "Cloudflare zone (the registered domain)"
  type        = string
}

variable "domains" {
  description = "Names that point to the external load balancer"
  type        = list(string)
}

variable "address" {
  description = "IP address or DNS name of the external load balancer"
  type        = string
}
