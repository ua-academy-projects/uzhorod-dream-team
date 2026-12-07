variable "clouds" {
  type = list(string)
}

variable "name" {
  type = string
}

variable "gcp_region" {
  type = string
}

variable "networks" {
  description = "Output networks of the network module"
  type        = any
}
