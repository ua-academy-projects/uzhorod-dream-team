moved {
  from = aws_iam_role.this
  to   = aws_iam_role.bastion
}

moved {
  from = aws_iam_instance_profile.this
  to   = aws_iam_instance_profile.bastion
}

moved {
  from = aws_instance.this
  to   = aws_instance.bastion
}

moved {
  from = aws_route.this
  to   = aws_route.to_peer
}
