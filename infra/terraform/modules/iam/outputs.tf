output "identities" {
  value = {
    gcp = try(module.gcp[0].identities, {})
    aws = try(module.aws[0].identities, {})
  }
}
