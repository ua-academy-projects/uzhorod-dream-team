output "arns" { value = { for k, v in aws_ecr_repository.service : k => v.arn } }
output "urls" { value = { for k, v in aws_ecr_repository.service : k => v.repository_url } }
