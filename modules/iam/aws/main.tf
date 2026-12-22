# The ssh key as a key pair; one IAM role with an instance profile per VM. What the role may do is decided by the role of the VM
# (config.json iam.roles): `aws_policies` = managed policies. The secrets and the images are in GCP: the pods reach them
# through Workload Identity Federation (root main.tf), not through the role of the node.
# EKS (managed): the roles of the cluster, of its nodes and of the two add-ons that call the AWS API (EBS CSI, AWS Load Balancer
# Controller, through EKS Pod Identity). That is access to AWS, not to the secrets: those stay behind WIF.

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

  # EKS: role => who assumes it (an AWS service; Pod Identity: also the ServiceAccount in kube-system) and its AWS managed
  # policies. The CNI policy is on the node role: the VPC CNI add-on runs without an identity of its own
  eks_roles = var.managed ? {
    cluster = { name = "cluster", service = "eks.amazonaws.com", service_account = null, policies = ["AmazonEKSClusterPolicy"] }
    node = { name = "node", service = "ec2.amazonaws.com", service_account = null, policies = [
      "AmazonEKSWorkerNodePolicy", "AmazonEKS_CNI_Policy", "AmazonEC2ContainerRegistryPullOnly",
    ] }
    ebs_csi = { name = "ebs-csi", service = "pods.eks.amazonaws.com", service_account = "ebs-csi-controller-sa", policies = ["AmazonEBSCSIDriverPolicyV2"] }
    lbc     = { name = "lbc", service = "pods.eks.amazonaws.com", service_account = "aws-load-balancer-controller", policies = [] }
  } : {}

  # "<role>/<policy>" => { role, policy }
  eks_attachments = {
    for b in flatten([for role, r in local.eks_roles : [for p in r.policies : { key = "${role}/${p}", role = role, policy = p }]]) : b.key => b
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

data "aws_iam_policy_document" "eks_assume" {
  for_each = local.eks_roles

  statement {
    # Pod Identity tags the session (namespace, ServiceAccount): the conditions below read those tags
    actions = each.value.service_account == null ? ["sts:AssumeRole"] : ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = [each.value.service]
    }

    dynamic "condition" {
      for_each = each.value.service_account == null ? {} : {
        "aws:RequestTag/kubernetes-namespace"       = "kube-system"
        "aws:RequestTag/kubernetes-service-account" = each.value.service_account
      }

      content {
        test     = "StringEquals"
        variable = condition.key
        values   = [condition.value]
      }
    }
  }
}

resource "aws_iam_role" "eks" {
  for_each = local.eks_roles

  name               = "${var.name}-eks-${each.value.name}"
  assume_role_policy = data.aws_iam_policy_document.eks_assume[each.key].json
}

resource "aws_iam_role_policy_attachment" "eks" {
  for_each = local.eks_attachments

  role       = aws_iam_role.eks[each.value.role].name
  policy_arn = "arn:aws:iam::aws:policy/${each.value.policy}"
}

# The policy the AWS Load Balancer Controller publishes with each release (docs/install/iam_policy.json), unchanged.
# Version: v3.8.0, the same as the chart of the controller (ansible role platform); a new controller brings a new file
resource "aws_iam_policy" "lbc" {
  count = var.managed ? 1 : 0

  name        = "${var.name}-eks-lbc"
  description = "${var.name}: AWS Load Balancer Controller v3.8.0"
  policy      = file("${path.module}/lbc-iam-policy.json")
}

resource "aws_iam_role_policy_attachment" "lbc" {
  count = var.managed ? 1 : 0

  role       = aws_iam_role.eks["lbc"].name
  policy_arn = aws_iam_policy.lbc[0].arn
}
