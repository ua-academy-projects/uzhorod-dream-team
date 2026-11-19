output "instances" {
  value = one(module.gcp[*].instances)
}
