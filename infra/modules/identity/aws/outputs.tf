output "ids" {
  value = {
    for k, p in aws_iam_instance_profile.node : k => {
      cloud        = "aws"
      id           = p.name
      principal_id = aws_iam_role.node[k].arn
      client_id    = aws_iam_role.node[k].unique_id
    }
  }
}
