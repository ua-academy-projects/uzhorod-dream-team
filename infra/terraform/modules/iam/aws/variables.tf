variable "cfg" {
  type = object({
    name_prefix = string
  })
  description = "Deployment config"
}

variable "vm_names" {
  type        = set(string)
  description = "VMs on this cloud. Each gets its own identity, which may pull every registry image."
}
