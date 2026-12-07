variable "clouds" {
  type = list(string)
}

variable "name" {
  type = string
}

variable "gcp" {
  description = "config.json providers.gcp"
  type        = any
}

variable "aws" {
  description = "config.json providers.aws"
  type        = any
}
