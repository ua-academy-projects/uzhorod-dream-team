variable "clouds" {
  type = list(string)
}

variable "name" {
  type = string
}

variable "gcp_region" {
  type = string
}

variable "servers" {
  description = "VM name => { zone, role, self_link }; each load balancer picks its backends by role. Names and zones come from config.json, so they are known at plan time"
  type        = map(object({ zone = string, self_link = string, role = string }))
}

variable "networks" {
  description = "Output networks of the network module"
  type        = any
}

variable "internal" {
  description = "Internal passthrough load balancer in front of the k8s API: backends by role, a static address (GCP only; AWS: the DNS name of the balancer), forwarding ports"
  type = object({
    role              = string
    address           = string
    ports             = list(string)
    health_check_port = number
  })
}

variable "external" {
  description = "External passthrough load balancer in front of the ingress: backends by role, forwarding ports"
  type = object({
    role              = string
    ports             = list(string)
    health_check_port = number
  })
}
