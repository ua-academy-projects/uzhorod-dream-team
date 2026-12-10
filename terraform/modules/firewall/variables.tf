variable "gcp_config" {
  description = "Resolved GCP configuration, or null when GCP is unused."
  type        = any
  default     = null
}

variable "aws_config" {
  description = "Resolved AWS configuration, or null when AWS is unused."
  type        = any
  default     = null
}

variable "gcp_network_id" {
  description = "GCP VPC network ID, or null without GCP."
  type        = string
  default     = null
}

variable "aws_vpc_id" {
  description = "AWS VPC ID, or null without AWS."
  type        = string
  default     = null
}

variable "aws_instances" {
  description = "AWS VM map; rules are limited to endpoints present here."
  type        = any
  default     = {}
}

variable "aws_rules" {
  description = "AWS service-to-service rules keyed by name."
  type        = map(object({ source = string, target = string, port = number, protocol = optional(string, "tcp") }))
  default     = {}
}

variable "aws_peer_cidr" {
  description = "GCP subnet CIDR allowed into AWS; null without intercloud routing."
  type        = string
  default     = null
}

variable "intercloud_ports" {
  description = "Application ports allowed between the clouds."
  type        = set(number)
  default     = []
}

variable "bastion_enabled" {
  description = "Create the AWS bastion security group."
  type        = bool
  default     = false
}

variable "gcp_peer_cidrs" {
  description = "AWS subnet CIDRs allowed into GCP."
  type        = list(string)
  default     = []
}

variable "azure" {
  description = "Azure network security inputs, or null."
  type = object({
    name                = string
    location            = string
    resource_group_name = string
    vm_subnet           = string
    vm_subnet_id        = string
    roles               = set(string)
    flows = list(object({
      name     = string
      from     = list(string)
      to       = list(string)
      protocol = string
      ports    = list(number)
    }))
    admin_cidrs      = list(string)
    bastion_ssh_port = number
  })
  default = null
}
