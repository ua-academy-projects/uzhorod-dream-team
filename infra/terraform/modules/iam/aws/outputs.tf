output "identities" {
  value = {
    for name, role in aws_iam_role.vm : name => {
      role_name        = role.name
      role_arn         = role.arn
      instance_profile = aws_iam_instance_profile.vm[name].name
    }
  }
}
