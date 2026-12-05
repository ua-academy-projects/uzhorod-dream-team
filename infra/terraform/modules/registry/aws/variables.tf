variable "cfg" {
  type = object({
    name_prefix = string
  })
}

variable "images" {
  type        = set(string)
  description = "Images to create a repository for"
}

variable "identities" {
  type        = map(object({ role_name = string }))
  description = "VM roles, by VM name. Each may pull every image."
}
