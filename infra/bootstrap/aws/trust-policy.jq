{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AccountPrincipals",
      "Effect": "Allow",
      "Principal": { "AWS": "arn:aws:iam::\($account_id):root" },
      "Action": "sts:AssumeRole"
    }
  ]
}
