output "instances" {
  value = one(module.gcp[*].instances)
}

output "bastions" {
  value = {
    gcp = one(module.gcp[*].bastion)
  }
}
