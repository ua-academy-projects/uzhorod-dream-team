output "secrets" {
  value = one(module.gcp[*].secrets)
}
