output "repository_url" {
  value = dirname(values(aws_ecr_repository.image)[0].repository_url)
}
