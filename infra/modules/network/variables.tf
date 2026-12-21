variable "gcp_config" {
  description = "Resolved GCP configuration, or null when GCP is unused."
  type        = any
  default     = null
}

variable "aws_config" {
  description = "Resolved AWS configuration, or null when AWS is unused."
  type        = any
  default     = null
}

variable "azure" {
  description = "Azure network settings (clouds.azure), or null."
  type = object({
    name    = string
    region  = string
    network = object({ cidr = string, vm_subnet = string })
    # The AKS node subnet when AKS runs here (clouds.azure.network.aks_subnet), else null.
    aks_subnet = optional(string)
  })
  default = null
}
