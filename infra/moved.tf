# Renamed: the module only ever held the K3s nodes' identity, not "Kubernetes nodes".
moved {
  from = module.gcp_kubernetes_nodes
  to   = module.k3s_node_identity
}
