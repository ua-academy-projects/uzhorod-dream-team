variable "cfg" {
  type = object({
    network = object({
      subnets = map(map(object({
        cidr = string
      })))
    })
    tailscale = object({
      router_tag = string
    })
  })
}
