variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "subnets" {
  type = map(object({ name = string, cidr = string }))
}

variable "pod_cidr" {
  description = "Secondary range of the private subnet for the pods of a managed cluster; null: none"
  type        = string
  default     = null
}

variable "service_cidr" {
  description = "Secondary range of the private subnet for the services of a managed cluster; null: none"
  type        = string
  default     = null
}
