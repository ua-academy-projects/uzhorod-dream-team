variable "cloud" {
  description = "Cloud of the cluster"
  type        = string
}

variable "name" {
  type = string
}

variable "project_id" {
  type = string
}

variable "region" {
  description = "GCP: region of the replica"
  type        = string
}

variable "names" {
  description = "Secrets to create (config.json secrets)"
  type        = list(string)
}

variable "values" {
  description = <<-EOT
    Secret name => value. A name without a value stays an empty secret, to be filled by hand.
    Which names are here must not depend on a value that is unknown at plan time (it becomes a for_each key).
  EOT
  type        = map(string)
  sensitive   = true
  default     = {}
}
