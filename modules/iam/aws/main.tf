# The ssh key as a key pair; one IAM role with an instance profile per VM. What the role may do is decided by the role of the VM
# (config.json iam.roles): `secrets` not empty = read the secrets of the secrets module, `aws_policies` = managed policies.
# The node reads them through the metadata service (IMDSv2, see the instances module).

locals {
  instances = { for name, vm in var.instances : name => vm if vm.cloud == "aws" }

  grants = {
    for name, vm in local.instances : name => try(var.roles[vm.role], { secrets = [], aws_policies = [] })
  }

  # "<vm>/<policy arn>" => { vm, arn }
  policy_attachments = {
    for b in flatten([
      for name, g in local.grants : [for arn in distinct(g.aws_policies) : { key = "${name}/${arn}", vm = name, arn = arn }]
    ]) : b.key => b
  }
}

resource "aws_key_pair" "this" {
  key_name   = var.name
  public_key = chomp(file(pathexpand(var.public_key_path)))
}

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
  for_each = local.instances

  name               = "${var.name}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_instance_profile" "vm" {
  for_each = local.instances

  name = "${var.name}-${each.key}"
  role = aws_iam_role.vm[each.key].name
}

# Only the secrets of the secrets module, not every secret of the account
resource "aws_iam_role_policy" "secrets" {
  for_each = { for name, g in local.grants : name => g if length(g.secrets) > 0 && length(var.secret_ids) > 0 }

  name = "secrets"
  role = aws_iam_role.vm[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
      Resource = values(var.secret_ids)
    }]
  })
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = local.policy_attachments

  role       = aws_iam_role.vm[each.value.vm].name
  policy_arn = each.value.arn
}
