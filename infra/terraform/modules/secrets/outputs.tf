output "secrets" {
  value = {
    gcp = merge(module.gcp[*].secrets...)
    aws = merge(module.aws[*].secrets...)
  }
}
