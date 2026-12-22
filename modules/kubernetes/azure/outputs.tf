output "cluster" {
  value = {
    id                   = azurerm_kubernetes_cluster.main.id # Azure Monitor: the scope of its rules and associations
    name                 = azurerm_kubernetes_cluster.main.name
    location             = azurerm_kubernetes_cluster.main.location
    api_address          = azurerm_kubernetes_cluster.main.fqdn # the public name of the private endpoint
    issuer               = azurerm_kubernetes_cluster.main.oidc_issuer_url
    ingress_address      = var.ingress.address
    ingress_address_name = var.ingress.name
  }
}
