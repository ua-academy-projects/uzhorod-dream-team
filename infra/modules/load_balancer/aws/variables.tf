variable "config" {
  description = "infra/config.json as a whole; this module uses prefix"
  type = object({
    prefix = string
  })
}

variable "subnet_cidr" {
  type = string
}

variable "network_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "api_nlb_ip_index" {
  description = "The index of the API's network load balancer's address in the subnet (kubernetes.api_nlb_ip_index): the API's private address"
  type        = number
}

variable "control_plane" {
  description = "control plane node name => its instance (id)"
  type        = map(string)
}
