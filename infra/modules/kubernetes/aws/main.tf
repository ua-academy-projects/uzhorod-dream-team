locals {
  tags = { app = var.config.prefix, managed-by = "terraform" }
  node_policies = [
    "AmazonEKSWorkerNodePolicy",
    "AmazonEKS_CNI_Policy",
    "AmazonEC2ContainerRegistryReadOnly",
    "service-role/AmazonEBSCSIDriverPolicy",
    "CloudWatchAgentServerPolicy",
  ]
  policies = merge([
    for name, node in var.nodes : {
      for policy in distinct(concat(local.node_policies, node.roles)) : "${name}/${policy}" => { node = name, policy = policy }
    }
  ]...)
}

resource "aws_iam_role" "cluster" {
  name = "${var.config.prefix}-eks"
  tags = local.tags

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "eks.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_security_group" "api" {
  name        = "${var.config.prefix}-eks-api"
  description = "The EKS API from the VPC: the VMs, and you through Tailscale on the bastion"
  vpc_id      = var.network_id
  tags        = merge(local.tags, { Name = "${var.config.prefix}-eks-api" })
}

resource "aws_vpc_security_group_ingress_rule" "api" {
  security_group_id = aws_security_group.api.id
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_eks_cluster" "k8s" {
  name     = var.config.prefix
  role_arn = aws_iam_role.cluster.arn
  tags     = local.tags

  vpc_config {
    subnet_ids              = var.subnet_ids
    security_group_ids      = [aws_security_group.api.id]
    endpoint_private_access = true
    endpoint_public_access  = false
  }

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }

  upgrade_policy {
    support_type = "STANDARD"
  }

  depends_on = [aws_iam_role_policy_attachment.cluster]
}

resource "aws_iam_role" "node" {
  for_each = var.nodes
  name     = "${var.config.prefix}-eks-${each.key}"
  tags     = local.tags

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each   = local.policies
  role       = aws_iam_role.node[each.value.node].name
  policy_arn = "arn:aws:iam::aws:policy/${each.value.policy}"
}

resource "aws_iam_role_policy" "secrets" {
  for_each = { for name, node in var.nodes : name => node if length(node.secrets) > 0 }
  name     = "read-own-secrets"
  role     = aws_iam_role.node[each.key].id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "secretsmanager:GetSecretValue", Resource = [for secret in each.value.secrets : var.secret_ids[secret]] }]
  })
}

resource "aws_launch_template" "node" {
  for_each = var.nodes
  name     = "${var.config.prefix}-eks-${each.key}"
  tags     = local.tags

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size = each.value.disk_gb
      volume_type = "gp3"
      encrypted   = true
    }
  }
}

resource "aws_eks_node_group" "node" {
  for_each        = var.nodes
  cluster_name    = aws_eks_cluster.k8s.name
  node_group_name = "${var.config.prefix}-${each.key}"
  node_role_arn   = aws_iam_role.node[each.key].arn
  subnet_ids      = [var.node_subnet_id]
  instance_types  = [each.value.size]
  labels          = { vm = each.key }
  tags            = local.tags

  launch_template {
    id      = aws_launch_template.node[each.key].id
    version = aws_launch_template.node[each.key].latest_version
  }

  scaling_config {
    desired_size = 1
    min_size     = 1
    max_size     = 1
  }

  update_config {
    max_unavailable = 1
  }

  depends_on = [aws_iam_role_policy_attachment.node, aws_iam_role_policy.secrets]
}

resource "aws_eks_addon" "ebs" {
  cluster_name         = aws_eks_cluster.k8s.name
  addon_name           = "aws-ebs-csi-driver"
  configuration_values = jsonencode({ defaultStorageClass = { enabled = true } })
  tags                 = local.tags

  depends_on = [aws_eks_node_group.node]
}

resource "aws_cloudwatch_log_group" "insights" {
  for_each          = toset(["application", "dataplane", "host", "performance"])
  name              = "/aws/containerinsights/${aws_eks_cluster.k8s.name}/${each.key}"
  retention_in_days = 7
  tags              = local.tags
}

resource "aws_eks_addon" "cloudwatch" {
  cluster_name = aws_eks_cluster.k8s.name
  addon_name   = "amazon-cloudwatch-observability"
  tags         = local.tags

  depends_on = [aws_eks_node_group.node, aws_cloudwatch_log_group.insights]
}
