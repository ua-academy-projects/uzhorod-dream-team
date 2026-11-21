output "secrets" {
  value = {
    gcp = try(module.gcp[0].secrets, {})
    aws = try(module.aws[0].secrets, {})
  }
}
