variable "project_id" {
  description = "GCP project of the K3s node service account."
  type        = string
}

variable "account_id" {
  description = "Account ID of the service account attached to every K3s node."
  type        = string
}

variable "secret_ids" {
  description = "Secret Manager secret IDs the application pods may read through the node identity."
  type        = set(string)
}

variable "repository" {
  description = "Artifact Registry repository the nodes pull application images from."
  type = object({
    location = string
    name     = string
  })
}

variable "token_secret_id" {
  description = "Secret Manager secret ID for the K3s cluster join token."
  type        = string
  default     = "datamonitor-k3s-token"
}

variable "permissions" {
  description = "Cloud-neutral permission words: read_images, connect_database, write_logs, write_metrics."
  type        = set(string)
  validation {
    condition     = length(setsubtract(var.permissions, ["read_images", "connect_database", "write_logs", "write_metrics"])) == 0
    error_message = "Unknown permission word."
  }
}
