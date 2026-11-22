output "gcp" {
  value = one(module.gcp[*])
}

output "aws" {
  value = one(module.aws[*])
}

output "public_ips" {
  value = merge(concat(module.gcp[*].public_ips, module.aws[*].public_ips)...)
}
