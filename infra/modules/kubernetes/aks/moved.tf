moved {
  from = azurerm_user_assigned_identity.this
  to   = azurerm_user_assigned_identity.aks
}

moved {
  from = azurerm_kubernetes_cluster.this
  to   = azurerm_kubernetes_cluster.aks
}
