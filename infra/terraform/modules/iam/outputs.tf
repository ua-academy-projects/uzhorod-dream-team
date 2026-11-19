output "identities" {
  value = one(module.gcp[*].identities)
}
