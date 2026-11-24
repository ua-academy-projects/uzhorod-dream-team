output "aws_security_group_ids" {
  value = try(module.aws[0].ids, {})
}
