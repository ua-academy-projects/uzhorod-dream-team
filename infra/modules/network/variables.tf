variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, region, zone, clouds.<cloud> (location, network), vms.instances (cloud) and k3s (cloud, nodes)"
  type = object({
    prefix        = string
    default_cloud = string
    region        = string
    zone          = string
    clouds        = any # each cloud's tables have their own shape (AWS has more subnets than GCP)
    vms = object({
      instances = map(object({ cloud = optional(string) }))
    })
    k3s = optional(object({
      cloud = optional(string)
      nodes = map(object({}))
    }))
  })

  validation {
    condition = alltrue([
      for cloud in distinct(concat([var.config.default_cloud], [for vm in values(var.config.vms.instances) : vm.cloud if vm.cloud != null])) :
      can(var.config.clouds[cloud].location.regions[var.config.region]) && can(var.config.clouds[cloud].location.zones[var.config.zone])
    ])
    error_message = "config.json: region \"${var.config.region}\" or zone \"${var.config.zone}\" is not in clouds.<cloud>.location of a cloud in use."
  }
}

variable "aws_account_id" {
  description = "The AWS account bootstrap.sh set up (TF_VAR_aws_account_id); empty = AWS not set up"
  type        = string
}
