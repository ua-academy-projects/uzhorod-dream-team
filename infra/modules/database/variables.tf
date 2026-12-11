variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, region, zone, clouds.<cloud> (location, network, database), vms.instances (ip_index, cloud), database, app.db_name and app.db_user"
  type = object({
    prefix        = string
    default_cloud = string
    region        = string
    zone          = string
    clouds        = any
    vms = object({
      instances = map(object({
        ip_index = number
        cloud    = optional(string)
      }))
    })
    database = object({
      type = string
      vm   = string
      managed = optional(object({
        version             = string
        size                = string
        disk_gb             = number
        deletion_protection = optional(bool, true)
      }))
    })
    app = object({ db_name = string, db_user = string })
  })
}

variable "networks" {
  description = "cloud => { network_id, ... }: the VPC is the only place the managed database can be reached from (modules/network)"
  type        = any
}

variable "firewall" {
  description = "cloud => what a VM gets from the firewall (modules/firewall): RDS lets in the VMs' security group"
  type        = map(map(list(string)))
}
