variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, zone, clouds.gcp (location, network), vms.instances (cloud, kubernetes) and kubernetes.managed"
  type = object({
    prefix        = string
    default_cloud = string
    zone          = string
    clouds        = any
    vms = object({
      instances = map(object({
        cloud      = optional(string)
        kubernetes = optional(string)
      }))
    })
    kubernetes = optional(object({ managed = bool }))
  })
}

variable "networks" {
  description = "cloud => its network (modules/network by_cloud): the cluster goes into it"
  type        = any
}
