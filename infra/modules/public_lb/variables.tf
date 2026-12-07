variable "config" {
  type = object({
    project = object({
      name_prefix = string
      region      = string
      zone        = string
    })
  })
}

variable "network_id" {
  type = string
}

variable "instances" {
  type = map(string)
}
