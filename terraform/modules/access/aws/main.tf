data "aws_partition" "current" {}
data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}
resource "aws_iam_role" "service" {
  for_each           = var.services
  name               = "${var.name}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.trust.json
}
resource "aws_iam_role_policy_attachment" "ssm" {
  for_each   = var.services
  role       = aws_iam_role.service[each.key].name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
data "aws_iam_policy_document" "service" {
  for_each = var.services
  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.secret_arns[each.key]]
  }
  dynamic "statement" {
    for_each = contains(keys(var.repository_arns), each.key) ? [1] : []
    content {
      actions   = ["ecr:GetAuthorizationToken"]
      resources = ["*"]
    }
  }
  dynamic "statement" {
    for_each = contains(keys(var.repository_arns), each.key) ? [1] : []
    content {
      actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
      resources = [var.repository_arns[each.key]]
    }
  }
}
resource "aws_iam_role_policy" "service" {
  for_each = var.services
  role     = aws_iam_role.service[each.key].id
  policy   = data.aws_iam_policy_document.service[each.key].json
}
resource "aws_iam_instance_profile" "service" {
  for_each = var.services
  name     = "${var.name}-${each.key}"
  role     = aws_iam_role.service[each.key].name
}
