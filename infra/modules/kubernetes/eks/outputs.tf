output "cluster" {
  value = {
    cloud       = "aws"
    name        = aws_eks_cluster.eks.name
    location    = var.region
    endpoint    = aws_eks_cluster.eks.endpoint
    oidc_issuer = aws_eks_cluster.eks.identity[0].oidc[0].issuer
  }
}

output "cluster_name" {
  value = aws_eks_cluster.eks.name
}

output "support_type" {
  value = aws_eks_cluster.eks.upgrade_policy[0].support_type
}

output "authentication_mode" {
  value = aws_eks_cluster.eks.access_config[0].authentication_mode
}

output "private_endpoint" {
  value = aws_eks_cluster.eks.vpc_config[0].endpoint_private_access
}

output "public_endpoint" {
  value = aws_eks_cluster.eks.vpc_config[0].endpoint_public_access
}

output "service_cidr" {
  value = aws_eks_cluster.eks.kubernetes_network_config[0].service_ipv4_cidr
}

output "node_count" {
  value = aws_eks_node_group.nodes.scaling_config[0].desired_size
}

output "instance_types" {
  value = aws_eks_node_group.nodes.instance_types
}

output "disk" {
  value = {
    type      = aws_launch_template.nodes.block_device_mappings[0].ebs[0].volume_type
    gb        = aws_launch_template.nodes.block_device_mappings[0].ebs[0].volume_size
    encrypted = tobool(aws_launch_template.nodes.block_device_mappings[0].ebs[0].encrypted)
  }
}

output "addons" {
  value = concat(
    [for a in aws_eks_addon.before_nodes : a.addon_name],
    [aws_eks_addon.coredns.addon_name],
    aws_eks_addon.monitoring[*].addon_name,
  )
}

output "cni_configuration" {
  value = local.cni_configuration
}

output "log_group_name" {
  value = try(aws_cloudwatch_log_group.insights["application"].name, null)
}

output "monitoring_configuration" {
  value = local.monitoring_configuration
}

output "metadata_hop_limit" {
  value = aws_launch_template.nodes.metadata_options[0].http_put_response_hop_limit
}
