variable "project_id" {
  description = "GCP project that owns the load balancers."
  type        = string
}

variable "region" {
  description = "Region of the internal load balancers; must match the subnet region."
  type        = string
}

variable "network_id" {
  description = "VPC network ID the forwarding rules and health-check firewall belong to."
  type        = string
}

variable "subnet_id" {
  description = "Subnetwork the internal frontend addresses are reserved in."
  type        = string
}

variable "load_balancers" {
  description = "Internal TCP load balancers keyed by name: fixed private address, TCP port, the Ansible group whose VMs are backends and the network tag those backends carry."
  type = map(object({
    address       = string
    port          = number
    backend_group = string
    target_tag    = string
  }))
  default = {}

  validation {
    condition     = alltrue([for name in keys(var.load_balancers) : can(regex("^[a-z][a-z0-9-]{0,40}$", name))])
    error_message = "Load balancer names must be lowercase GCP resource names of at most 41 characters."
  }
}

variable "instances" {
  description = "Candidate backend VMs keyed by resource key, with their self link, zone, private IP and Ansible groups."
  type = map(object({
    self_link  = string
    zone       = string
    network_ip = string
    groups     = list(string)
  }))
}
