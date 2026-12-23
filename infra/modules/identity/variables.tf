variable "config" {
  type = any
}

variable "clouds_used" {
  type = set(string)
}

variable "network" {
  type = any
}

variable "vm_specs" {
  type = map(object({
    cloud = string
  }))
}

variable "bastion_specs" {
  type = map(any)
}
