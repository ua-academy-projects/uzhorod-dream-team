data "aws_iam_policy_document" "pull" {
  for_each = var.identities

  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
    ]
    resources = [for repository in aws_ecr_repository.image : repository.arn]
  }
}

resource "aws_iam_role_policy" "pull" {
  for_each = var.identities

  name   = "${var.cfg.name_prefix}-registry"
  role   = each.value.role_name
  policy = data.aws_iam_policy_document.pull[each.key].json
}
