data "aws_iam_policy_document" "read" {
  for_each = var.vm_secrets

  statement {
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [for name in each.value : aws_secretsmanager_secret.secret[name].arn]
  }
}

resource "aws_iam_role_policy" "read" {
  for_each = var.vm_secrets

  name   = "${var.cfg.name_prefix}-secrets"
  role   = var.identities[each.key].role_name
  policy = data.aws_iam_policy_document.read[each.key].json
}
