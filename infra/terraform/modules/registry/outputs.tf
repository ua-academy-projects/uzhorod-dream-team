output "repo_id" {
  value = one(module.gcp[*].repo_id)
}

output "repository_url" {
  value = one(module.gcp[*].repository_url)
}
