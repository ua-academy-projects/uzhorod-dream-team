output "instances" {
  value = merge(concat(module.gcp[*].instances, module.aws[*].instances)...)
}

output "bastions" {
  value = {
    gcp = one(module.gcp[*].bastion)
    aws = one(module.aws[*].bastion)
  }
}
