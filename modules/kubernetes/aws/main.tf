# EKS: a private cluster, its nodes (managed node groups) in the private subnets, the pods take addresses of those subnets
# (VPC CNI). The API has a private endpoint only, with a public name that resolves to it: from the tailnet through the bastion,
# as in the other clouds. The network, the security groups, the way out, the address of the ingress and the roles come ready
# from the other modules.
#
# Not in config.json terms: kubernetes.pod_cidr does nothing here (the pods are in the subnets); version = auto takes the
# latest version once, at creation, the minor versions are not upgraded by themselves; defaults.secure_boot does nothing (the
# AMI of EKS has no UEFI Secure Boot), as for the VMs in AWS.

locals {
  # the administrator of the cluster: whoever runs Terraform, as a role (<name>-terraform of bootstrap/bootstrap.sh), not as
  # its session. kubectl assumes the same role (ansible), so the kubeconfig holds no keys
  admin_arn = data.aws_iam_session_context.current.issuer_arn

  # needed by the nodes to become Ready, so before them; the rest needs nodes
  base_addons = toset(["vpc-cni", "kube-proxy", "eks-pod-identity-agent"])

  ami_type = "AL2023_x86_64_STANDARD" # x86 sizes only: an ARM one (t4g) would need images arm64 of osm as well
}

data "aws_caller_identity" "current" {}

data "aws_iam_session_context" "current" {
  arn = data.aws_caller_identity.current.arn
}

resource "aws_eks_cluster" "main" {
  name                = "${var.name}-aws"
  role_arn            = var.roles.cluster
  deletion_protection = var.deletion_protection

  # no add-ons of its own: the managed ones below, whose versions EKS keeps
  bootstrap_self_managed_addons = false

  # access entries only (no aws-auth ConfigMap); the creator is no administrator by itself, the access entry below is
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }

  # the default EXTENDED costs six times more after 14 months; STANDARD upgrades the cluster at the end of standard support
  upgrade_policy {
    support_type = "STANDARD"
  }

  vpc_config {
    subnet_ids              = values(var.subnet_ids)
    security_group_ids      = [var.api_security_group_id]
    endpoint_private_access = true
    endpoint_public_access  = false
  }

  kubernetes_network_config {
    ip_family         = "ipv4"
    service_ipv4_cidr = var.service_cidr
  }

  lifecycle {
    precondition {
      condition     = var.maintenance_window == null
      error_message = "kubernetes.managed.maintenance_window: EKS has no maintenance window (its managed node groups do not upgrade by themselves), set it to null."
    }

    precondition {
      condition     = length(var.zones) >= 2
      error_message = "providers.aws.zones: EKS needs at least two zones (its API has an endpoint in the private subnet of each)."
    }

    precondition {
      condition = can(cidrhost(var.service_cidr, 0)) && try(
        tonumber(split("/", var.service_cidr)[1]) >= 12 && tonumber(split("/", var.service_cidr)[1]) <= 24
        && anytrue([for block in ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"] :
          cidrhost("${split("/", var.service_cidr)[0]}/${split("/", block)[1]}", 0) == split("/", block)[0]
        ]), false
      )
      error_message = "kubernetes.service_cidr: EKS takes a range from /12 to /24 in 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16."
    }

    precondition {
      condition     = length(var.node_pools) > 0
      error_message = "kubernetes.managed.node_pools: at least one pool."
    }

    precondition {
      condition = alltrue([for pool in values(var.node_pools) : try(
        pool.machine_type != null && pool.disk_type != null
        && length(pool.zones) > 0 && alltrue([for zone in pool.zones : contains(var.zones, zone)])
        && pool.nodes_per_zone >= 1 && floor(pool.nodes_per_zone) == pool.nodes_per_zone, false
      )])
      error_message = "kubernetes.managed.node_pools.*: size and disk_type are keys of providers.aws.sizes and disk_types, zones are keys of providers.aws.zones (at least one), nodes_per_zone is a whole number from 1."
    }
  }
}

resource "aws_eks_access_entry" "admin" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = local.admin_arn
}

resource "aws_eks_access_policy_association" "admin" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_eks_access_entry.admin.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}

resource "aws_eks_addon" "base" {
  for_each = local.base_addons

  cluster_name = aws_eks_cluster.main.name
  addon_name   = each.key
}

# The groups of the nodes are set here, so EKS does not add the cluster security group by itself: both are given. IMDSv2 with
# a hop limit of 1: a pod (not hostNetwork) does not reach the role of its node (decision 5 of docs/architecture.md)
resource "aws_launch_template" "pool" {
  for_each = var.node_pools

  name_prefix = "${var.name}-${each.key}-"

  vpc_security_group_ids = [
    aws_eks_cluster.main.vpc_config[0].cluster_security_group_id,
    var.node_security_group_id,
  ]

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda" # the root device of the AMI of EKS (AL2023)

    ebs {
      volume_size           = each.value.disk_size_gb
      volume_type           = each.value.disk_type
      encrypted             = true
      delete_on_termination = true
    }
  }

  # the default tags of the provider do not reach what the node group launches. node_pool marks a node of EKS: the inventory
  # (ian.main.multicloud) leaves such VMs out, as it does the nodes of GKE
  dynamic "tag_specifications" {
    for_each = toset(["instance", "volume"])

    content {
      resource_type = tag_specifications.key
      tags          = { Name = "${var.name}-${each.key}", project = var.name, node_pool = each.key }
    }
  }
}

# min = max = desired: no autoscaling, the size is that of the config
resource "aws_eks_node_group" "pool" {
  for_each = var.node_pools

  cluster_name    = aws_eks_cluster.main.name
  node_group_name = each.key
  node_role_arn   = var.roles.node
  subnet_ids      = [for zone in each.value.zones : var.subnet_ids[zone]]
  instance_types  = [each.value.machine_type]
  ami_type        = local.ami_type

  scaling_config {
    desired_size = length(each.value.zones) * each.value.nodes_per_zone
    min_size     = length(each.value.zones) * each.value.nodes_per_zone
    max_size     = length(each.value.zones) * each.value.nodes_per_zone
  }

  update_config {
    max_unavailable = 1
  }

  launch_template {
    id      = aws_launch_template.pool[each.key].id
    version = aws_launch_template.pool[each.key].latest_version
  }

  depends_on = [aws_eks_addon.base]
}

resource "aws_eks_addon" "coredns" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "coredns"

  depends_on = [aws_eks_node_group.pool]
}

# Disks for the PVCs, with a default StorageClass: EKS has none since 1.30. The controller does not reach IMDS (hop limit 1),
# but needs no region from here: EKS sets AWS_REGION in the add-on itself, a second one in controller.env fails its creation.
# The volumes carry the tag of the project, so none is left over unseen after a destroy
resource "aws_eks_addon" "ebs_csi" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "aws-ebs-csi-driver"
  configuration_values = jsonencode({
    defaultStorageClass = { enabled = true }
    controller = {
      extraVolumeTags = { project = var.name }
    }
  })

  pod_identity_association {
    role_arn        = var.roles.ebs_csi
    service_account = "ebs-csi-controller-sa"
  }

  depends_on = [aws_eks_node_group.pool]
}

# The controller itself is installed by the ansible role platform; its ServiceAccount gets the role here
resource "aws_eks_pod_identity_association" "lbc" {
  cluster_name    = aws_eks_cluster.main.name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = var.roles.lbc
}
