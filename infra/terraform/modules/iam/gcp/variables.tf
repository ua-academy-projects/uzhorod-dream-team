variable "cfg" {
  type = object({
    name_prefix = string
    gcp = object({
      project_id = string
    })
    k8s = object({
      namespace              = string
      workload_identity_pool = string
    })
    services = map(object({
      namespace = optional(string)
    }))
  })
  description = "Deployment config"
}

variable "vm_names" {
  type        = set(string)
  description = "VMs on this cloud. Each gets its own identity."
}
