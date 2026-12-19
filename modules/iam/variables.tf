variable "clouds" {
  type = list(string)
}

variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "instances" {
  description = "VM name => { cloud, role }; the role (config.json instances.<name>.role) decides what the VM account gets"
  type = map(object({
    cloud = string
    role  = string
  }))
}

variable "roles" {
  description = "Role of a VM => IAM of its account (config.json iam.roles): `project` = GCP project roles, `aws_policies` = AWS managed policy ARNs. Secrets and images: Workload Identity Federation, in every cloud"
  type = map(object({
    project      = optional(list(string), [])
    aws_policies = optional(list(string), [])
  }))
}

variable "ssh_user" {
  type = string
}

variable "public_key_path" {
  type = string
}
