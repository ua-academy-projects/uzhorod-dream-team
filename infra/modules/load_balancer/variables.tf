variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, region, zone, clouds.<cloud> (location, network), vms.instances (cloud, k3s) and k3s.api_nlb_ip_index"
  type = object({
    prefix        = string
    default_cloud = string
    region        = string
    zone          = string
    clouds        = any
    vms = object({
      instances = map(object({
        cloud = optional(string)
        k3s   = optional(string)
      }))
    })
    k3s = optional(object({
      api_nlb_ip_index = number
    }))
  })
}

variable "networks" {
  description = "cloud => its network (modules/network by_cloud)"
  type        = any
}

variable "instances" {
  description = "VM name => { cloud, id, internal_ip } (modules/vm instances: the k3s nodes among them)"
  type = map(object({
    cloud       = string
    id          = string
    internal_ip = string
  }))
}
