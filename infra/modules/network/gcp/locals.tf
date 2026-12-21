locals {
  config = var.config.network
  kubernetes_ranges = var.config.kubernetes_ranges == null ? [] : [
    { name = "${local.config.subnet.name}-pods", cidr = var.config.kubernetes_ranges.pods },
    { name = "${local.config.subnet.name}-services", cidr = var.config.kubernetes_ranges.services },
  ]
}
