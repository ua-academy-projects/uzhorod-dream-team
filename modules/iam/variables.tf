variable "clouds" {
  type = list(string)
}

variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "bucket" {
  description = "The bucket of the project (config.json storage.bucket): the state and the artifacts the nodes download"
  type        = string
}

variable "artifacts_prefix" {
  description = "Prefix of the artifacts in the bucket; the artifacts roles are granted on these objects only (the state is in the same bucket)"
  type        = string
}

variable "instances" {
  description = "VM name => { cloud, role }; the role (config.json instances.<name>.role) decides what the VM account gets"
  type = map(object({
    cloud = string
    role  = string
  }))
}

variable "roles" {
  description = "VM role => IAM roles of its account: on the project, on the artifacts (storage.artifacts_prefix of the bucket), on every secret (config.json iam.roles). AWS: secrets not empty = read access to the secrets, aws_policies = managed policy ARNs; project and artifacts are GCP only"
  type = map(object({
    project      = optional(list(string), [])
    artifacts    = optional(list(string), [])
    secrets      = optional(list(string), [])
    aws_policies = optional(list(string), [])
  }))
}

variable "secret_ids" {
  description = "Secret name => secret id (the secrets module); the secret roles are granted on each of them"
  type        = map(string)
  default     = {}
}

variable "ssh_user" {
  type = string
}

variable "public_key_path" {
  type = string
}
