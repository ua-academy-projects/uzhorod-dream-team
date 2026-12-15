variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_ids" {
  type = map(string)
}

variable "servers" {
  description = "VM name => { zone, role, self_link, nic_id }; each load balancer picks its backends by role. Names and roles come from config.json, so they are known at plan time"
  type        = map(object({ zone = string, self_link = string, role = string, nic_id = string }))
}

variable "internal" {
  description = "Internal passthrough load balancer in front of the k8s API: backends by role, a static address, forwarding ports"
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
