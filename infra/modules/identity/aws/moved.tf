moved {
  from = aws_iam_role.this
  to   = aws_iam_role.node
}

moved {
  from = aws_iam_instance_profile.this
  to   = aws_iam_instance_profile.node
}
