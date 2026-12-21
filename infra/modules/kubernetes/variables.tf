variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, default_cloud, zone, clouds.<cloud> (location, network, vms, iam), vms (defaults, instances: the workers are the nodes) and kubernetes.managed"
  type = object({
    prefix        = string
    default_cloud = string
    zone          = string
    clouds        = any
    vms = object({
      defaults = object({
        size        = string
        disk_type   = string
        disk_gb     = number
        permissions = list(string)
      })
      instances = map(object({
        cloud       = optional(string)
        size        = optional(string)
        disk_type   = optional(string)
        disk_gb     = optional(number)
        permissions = optional(list(string), [])
        secrets     = optional(list(string), [])
        kubernetes  = optional(string)
      }))
    })
    kubernetes = optional(object({ managed = bool }))
  })

  validation {
    condition     = !try(var.config.kubernetes.managed, false) || length([for vm in values(var.config.vms.instances) : vm if vm.kubernetes == "control_plane"]) == 0
    error_message = "config.json: with kubernetes.managed the cloud runs the control plane: no VM has \"kubernetes\": \"control_plane\"."
  }

  validation {
    condition     = !try(var.config.kubernetes.managed, false) || alltrue([for vm in values(var.config.vms.instances) : vm.kubernetes == null || contains(["gcp", "aws", "azure"], coalesce(vm.cloud, var.config.default_cloud))])
    error_message = "config.json: managed Kubernetes is GKE, EKS or AKS: the workers must be in gcp, aws or azure."
  }

  validation {
    condition = !try(var.config.kubernetes.managed, false) || alltrue([
      for vm in values(var.config.vms.instances) :
      vm.kubernetes != "worker" || coalesce(vm.cloud, var.config.default_cloud) == "aws" || can(cidrhost(var.config.clouds[coalesce(vm.cloud, var.config.default_cloud)].network.pods_cidr, 0)) && can(cidrhost(var.config.clouds[coalesce(vm.cloud, var.config.default_cloud)].network.services_cidr, 0))
    ])
    error_message = "config.json: GKE and AKS need clouds.<cloud>.network.pods_cidr and services_cidr (EKS gives the pods the subnet's addresses)."
  }

  validation {
    condition = !try(var.config.kubernetes.managed, false) || alltrue([
      for name, vm in var.config.vms.instances :
      vm.kubernetes != "worker" || coalesce(vm.cloud, var.config.default_cloud) != "azure" || can(regex("^[a-z][a-z0-9]{0,11}$", replace(name, "-", "")))
    ])
    error_message = "config.json: in AKS a worker's name (its dashes dropped) is its node pool's: a lowercase letter, then lowercase letters and digits, 12 at most (e.g. worker-1)."
  }
}

variable "networks" {
  description = "cloud => its network (modules/network by_cloud): the cluster goes into it"
  type        = any
}

variable "secrets" {
  description = "cloud => { secret => its id } (modules/secrets by_cloud): the nodes read the secrets of their workers"
  type        = any
}

variable "firewall" {
  description = "cloud => what a VM gets so the firewall rules apply to it (modules/firewall): GKE's nodes get the VMs' tags"
  type        = map(map(list(string)))
}
