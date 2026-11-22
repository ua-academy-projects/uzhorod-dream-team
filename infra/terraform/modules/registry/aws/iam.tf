data "aws_iam_policy_document" "pull" {
  for_each = var.vm_images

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
    resources = [for image in each.value : aws_ecr_repository.image[image].arn]
  }
}

resource "aws_iam_role_policy" "pull" {
  for_each = var.vm_images

  name   = "${var.cfg.name_prefix}-registry"
  role   = var.identities[each.key].role_name
  policy = data.aws_iam_policy_document.pull[each.key].json
}
