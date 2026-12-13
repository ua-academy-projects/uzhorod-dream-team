variable "project_id" {
  description = "GCP project of the bastion."
  type        = string
}

variable "zone" {
  description = "Zone of the bastion."
  type        = string
}

variable "bastion_name" {
  description = "Bastion VM name; pass the compute output so the VM exists before its IAM binding."
  type        = string
}

variable "ssh_port" {
  description = "SSH port of the bastion; the IAP binding allows only this destination port."
  type        = number
}

variable "members" {
  description = "IAM principals (user:, group:, serviceAccount:) allowed to open IAP tunnels to the bastion."
  type        = set(string)
}
