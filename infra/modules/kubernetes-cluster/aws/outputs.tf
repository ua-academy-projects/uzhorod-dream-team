output "name" {
  description = "Cluster name."
  value       = aws_eks_cluster.main.name
}

output "endpoint" {
  description = "Private API endpoint."
  value       = aws_eks_cluster.main.endpoint
}
