variable "config" {
  type = object({
    project = object({
      name_prefix = string
      region      = string
    })
    network = object({
      subnet_cidr = string
      psa_cidr    = string
    })
    vms = map(object({
      ip = string
    }))
    app = object({
      POSTGRES_BACKEND = string
    })
    k3s = object({
      api_ip = string
    })
  })

  validation {
    condition = !can(cidrhost(var.config.network.psa_cidr, 0)) || !can(cidrhost(var.config.network.subnet_cidr, 0)) || (
      cidrhost("${split("/", var.config.network.psa_cidr)[0]}/${min(tonumber(split("/", var.config.network.psa_cidr)[1]), tonumber(split("/", var.config.network.subnet_cidr)[1]))}", 0) !=
      cidrhost("${split("/", var.config.network.subnet_cidr)[0]}/${min(tonumber(split("/", var.config.network.psa_cidr)[1]), tonumber(split("/", var.config.network.subnet_cidr)[1]))}", 0)
    )
    error_message = "network.psa_cidr must not overlap network.subnet_cidr."
  }

  validation {
    condition     = length(distinct([for v in values(var.config.vms) : v.ip])) == length(var.config.vms)
    error_message = "Every VM must have a unique ip in vms."
  }

  validation {
    condition = alltrue([
      for v in values(var.config.vms) : can(cidrhost(var.config.network.subnet_cidr, 0)) && cidrhost("${v.ip}/${split("/", var.config.network.subnet_cidr)[1]}", 0) == cidrhost(var.config.network.subnet_cidr, 0)
    ])
    error_message = "Every vms.<key>.ip must be inside network.subnet_cidr."
  }

  validation {
    condition = !can(cidrhost(var.config.network.subnet_cidr, -1)) || alltrue([
      for v in values(var.config.vms) : !contains([for i in [0, 1, -2, -1] : cidrhost(var.config.network.subnet_cidr, i)], v.ip)
    ])
    error_message = "The first two and the last two addresses of network.subnet_cidr are reserved by GCP; pick another vms.<key>.ip."
  }

  validation {
    condition     = !can(cidrhost(var.config.network.subnet_cidr, 0)) || cidrhost("${var.config.k3s.api_ip}/${split("/", var.config.network.subnet_cidr)[1]}", 0) == cidrhost(var.config.network.subnet_cidr, 0)
    error_message = "k3s.api_ip must be inside network.subnet_cidr."
  }

  validation {
    condition     = !contains([for v in values(var.config.vms) : v.ip], var.config.k3s.api_ip)
    error_message = "k3s.api_ip must not be the ip of a VM in vms."
  }

  validation {
    condition     = !can(cidrhost(var.config.network.subnet_cidr, -1)) || !contains([for i in [0, 1, -2, -1] : cidrhost(var.config.network.subnet_cidr, i)], var.config.k3s.api_ip)
    error_message = "The first two and the last two addresses of network.subnet_cidr are reserved by GCP; pick another k3s.api_ip."
  }
}
