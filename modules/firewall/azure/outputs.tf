output "application_security_groups" {
  value = { for tag, asg in azurerm_application_security_group.role : tag => asg.id }

  # whoever joins a group (the VMs, the nodes of AKS) starts with all the rules in place: under the deny alone AKS could not
  # bring its nodes up
  depends_on = [
    azurerm_subnet_network_security_group_association.subnet,
    azurerm_network_security_rule.bastion_ssh,
    azurerm_network_security_rule.tailscale,
    azurerm_network_security_rule.bastion_to_nodes,
    azurerm_network_security_rule.cluster_tcp,
    azurerm_network_security_rule.cluster_udp,
    azurerm_network_security_rule.cluster_icmp,
    azurerm_network_security_rule.health_check,
    azurerm_network_security_rule.ingress,
    azurerm_network_security_rule.forward,
    azurerm_network_security_rule.database,
    azurerm_network_security_rule.deny_all,
    azurerm_network_security_rule.aks,
  ]
}
