# The ssh key as a key pair; one IAM role with an instance profile per VM. What the role may do is decided by the role of the VM
# (config.json iam.roles): `aws_policies` = managed policies. The secrets and the images are in GCP: the pods reach them
# through Workload Identity Federation (root main.tf), not through the role of the node.

locals {
  instances = { for name, vm in var.instances : name => vm if vm.cloud == "aws" }

  grants = {
    for name, vm in local.instances : name => try(var.roles[vm.role], { aws_policies = [] })
  }

  # "<vm>/<policy arn>" => { vm, arn }
  policy_attachments = {
    for b in flatten([
      for name, g in local.grants : [for arn in distinct(g.aws_policies) : { key = "${name}/${arn}", vm = name, arn = arn }]
    ]) : b.key => b
  }
}

resource "aws_key_pair" "ssh" {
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

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = local.policy_attachments

  role       = aws_iam_role.vm[each.value.vm].name
  policy_arn = each.value.arn
}
