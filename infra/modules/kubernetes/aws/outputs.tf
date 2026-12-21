output "name" {
  value = aws_eks_cluster.k8s.name
}

output "zone" {
  value = null
}

output "api_address" {
  description = "The API's name: public DNS gives its private addresses (through the bastion's Tailscale)"
  value       = aws_eks_cluster.k8s.endpoint
}
