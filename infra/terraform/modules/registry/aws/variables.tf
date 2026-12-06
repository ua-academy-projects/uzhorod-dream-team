variable "cfg" {
  type = object({
    name_prefix = string
  })
}

variable "images" {
  type        = set(string)
  description = "Images to create a repository for"
}
