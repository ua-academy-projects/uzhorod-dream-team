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

variable "azure" {
  description = "config.json providers.azure"
  type        = any
}

variable "pod_cidr" {
  description = "GCP: range of the pods of a managed cluster (secondary range of the private subnet); null for k3s, its pods are in an overlay"
  type        = string
  default     = null
}

variable "service_cidr" {
  description = "GCP: range of the services of a managed cluster (secondary range of the private subnet); null for k3s"
  type        = string
  default     = null
}

variable "managed_cloud" {
  description = "The cloud of the managed cluster, null for k3s"
  type        = string
  default     = null
}
