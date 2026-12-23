variable "config" {
  type = object({
    project = object({
      id          = string
      name_prefix = string
    })
  })
}

variable "kubernetes" {
  type = any
}

variable "locations" {
  type = map(object({
    region = string
    zone   = string
  }))
}

variable "network" {
  type = any
}

variable "subnets" {
  type = map(string)
}

variable "gke_node_email" {
  type    = string
  default = null
}

variable "monitoring" {
  type    = bool
  default = false
}

variable "eks_security_group_ids" {
  type    = list(string)
  default = []
}
