variable "config" {
  type = any
}

variable "clouds_used" {
  type = set(string)
}

variable "nat_clouds" {
  type = set(string)
}

variable "locations" {
  type = map(object({
    region = string
    zone   = string
  }))
}

variable "vm_specs" {
  type = map(object({
    cloud = string
    ip    = string
  }))
}

variable "bastion_specs" {
  type = map(object({
    ip = string
  }))
}

variable "kubernetes" {
  type    = any
  default = { type = "k3s" }
}
