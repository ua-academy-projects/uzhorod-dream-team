data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "vm" {
  for_each = var.vm_names

  name               = "${var.cfg.name_prefix}-${each.key}"
  path               = "/${var.cfg.name_prefix}/"
  description        = "Kyiv Air ${title(each.key)}"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_instance_profile" "vm" {
  for_each = aws_iam_role.vm

  name = each.value.name
  path = each.value.path
  role = each.value.name
}
