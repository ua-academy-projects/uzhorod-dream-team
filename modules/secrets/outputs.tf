output "secret_ids" {
  description = "Secret name => secret id (GCP) or ARN (AWS)"
  value       = merge(concat([{}], module.gcp[*].secret_ids, module.aws[*].secret_ids)...)
}
