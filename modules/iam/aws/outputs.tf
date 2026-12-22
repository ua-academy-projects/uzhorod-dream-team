output "access" {
  value = {
    aws = {
      user       = var.ssh_user
      public_key = aws_key_pair.ssh.public_key
      key_name   = aws_key_pair.ssh.key_name
    }
  }
}

output "instance_profiles" {
  value = { for name, p in aws_iam_instance_profile.vm : name => p.name }
}

output "eks_roles" {
  description = "EKS: { cluster, node, ebs_csi, lbc } => role ARN, ready to use: the policies are attached (null without EKS)"
  value       = var.managed ? { for role, r in aws_iam_role.eks : role => r.arn } : null

  depends_on = [aws_iam_role_policy_attachment.eks, aws_iam_role_policy_attachment.lbc]
}
