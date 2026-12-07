variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Kind => zone => subnet id"
  type        = map(map(string))
}

variable "servers" {
  description = "VM name => { zone, role, self_link (instance id) }"
  type        = map(object({ zone = string, self_link = string, role = string }))
}

variable "internal" {
  type = object({
    role              = string
    address           = string
    ports             = list(string)
    health_check_port = number
  })
}

variable "external" {
  type = object({
    role              = string
    ports             = list(string)
    health_check_port = number
  })
}
