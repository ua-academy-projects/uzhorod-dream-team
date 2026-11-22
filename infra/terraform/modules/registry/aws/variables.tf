variable "cfg" {
  type = object({
    name_prefix = string
  })
}

variable "vm_images" {
  type        = map(set(string))
  description = "Images each VM may pull, by VM name"
}

variable "identities" {
  type        = map(object({ role_name = string }))
  description = "VM roles used to grant pull access"
}
