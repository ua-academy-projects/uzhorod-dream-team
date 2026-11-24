output "profiles" { value = { for k, v in aws_iam_instance_profile.service : k => v.name } }
