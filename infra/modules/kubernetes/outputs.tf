output "cluster" {
  value = one(concat(module.gke[*].cluster, module.aks[*].cluster, module.eks[*].cluster))
}

output "gke" {
  value = module.gke
}

output "aks" {
  value = module.aks
}

output "eks" {
  value = module.eks
}
