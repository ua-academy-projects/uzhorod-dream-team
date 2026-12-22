output "cluster" {
  value = {
    id                   = aws_eks_cluster.main.arn
    name                 = aws_eks_cluster.main.name
    location             = var.region
    api_address          = trimprefix(aws_eks_cluster.main.endpoint, "https://") # a public name of the private endpoint
    issuer               = aws_eks_cluster.main.identity[0].oidc[0].issuer
    ingress_address      = var.ingress.address
    ingress_address_name = var.ingress.name
  }
}
