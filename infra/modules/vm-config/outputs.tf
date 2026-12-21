output "declared_instances" {
  description = "config.json instances with their profiles expanded (instance fields win)."
  value       = local.declared_instances
}

output "instances" {
  description = "VM declarations normalized with provider defaults and general fallbacks."
  value       = local.instances
}

output "active_vm_clouds" {
  description = "Clouds that hold at least one application VM."
  value       = local.active_vm_clouds
}

output "intercloud_enabled" {
  description = "True when intercloud routing is enabled and VMs run in more than one cloud."
  value       = local.intercloud_enabled
}

output "k3s_node_keys" {
  description = "Resource keys of GCP VMs in the configured K3s node groups."
  value       = local.k3s_node_keys
}

output "k3s_node_identity" {
  description = "True when the K3s nodes get the shared node service account."
  value       = local.k3s_node_identity
}

output "gcp_instances" {
  description = "GCP application VMs keyed by resource key, ready for the compute module."
  value       = local.gcp_instances
}

output "gcp_bastion" {
  description = "The GCP bastion as a one-entry map, or empty when no GCP VM exists."
  value       = local.gcp_bastion
}

output "aws_instances" {
  description = "AWS application VMs keyed by resource key, ready for the compute module."
  value       = local.aws_instances
}

output "gcp_firewall_rules" {
  description = "GCP firewall rules: the configured edge rules plus one rule per network flow."
  value       = local.gcp_firewall_rules
}

output "aws_rules" {
  description = "AWS security group rules generated from the network flows."
  value       = local.aws_flow_rules
}

output "aws_bastion" {
  description = "The AWS bastion settings Terraform builds it from, with size, os and disk words translated."
  value       = local.aws_bastion_resolved
}

output "gcp_load_balancer_addresses" {
  description = "Private address of each GCP internal load balancer, from its ip_index."
  value       = local.gcp_load_balancer_addresses
}

output "fixed_ips" {
  description = "Every fixed private address per cloud (VMs, bastions, load balancers)."
  value       = { gcp = local.gcp_fixed_ips, aws = local.aws_fixed_ips, azure = local.azure_fixed_ips }
}

output "ansible" {
  description = "Resolved VMs for Ansible (written to .deploy/resolved.json by terraform/resolve)."
  value = {
    instances                   = local.instances
    intercloud_enabled          = local.intercloud_enabled
    gcp_firewall_rules          = local.gcp_firewall_rules
    service_names               = local.service_names
    gcp_load_balancer_addresses = local.gcp_load_balancer_addresses
    ports                       = local.ports
    kubernetes = local.kubernetes == null ? null : {
      engine    = local.engine
      cloud     = local.kubernetes_cloud
      namespace = local.kubernetes.namespace
    }
    gcp = { for key, vm in merge(local.gcp_instances, local.gcp_bastion) : key => merge(
      { for field in local.ansible_gcp_fields : field => try(vm[field], null) },
      { groups = try(vm.groups, []) }
    ) }
    aws = { for key, vm in merge(local.aws_instances, local.aws_bastion) : key => merge(
      { for field in local.ansible_aws_fields : field => try(vm[field], null) },
      { name = coalesce(try(vm.name, null), "${local.aws.name}-${key}"), startup = try(vm.startup, { type = "none" }), groups = try(vm.groups, []) }
    ) }
  }
}

output "k3s_node_access" {
  description = "Permission words and service secrets of the shared K3s node identity."
  value       = local.k3s_node_access
}

output "azure_instances" {
  description = "Azure VMs keyed by resource key, with words translated."
  value       = local.azure_instances
}

output "azure_bastion" {
  description = "The Azure bastion, or null when no VM runs in Azure."
  value       = local.azure_bastion
}

output "azure_flow_rules" {
  description = "network_flows that apply to Azure, with port numbers."
  value       = local.azure_flow_rules
}

output "azure_roles" {
  description = "Roles of the Azure VMs, bastion included: one application security group each."
  value       = local.azure_roles
}

output "service_names" {
  description = "Per-service secret (and GCP service account) names, keyed by cloud and service."
  value       = local.service_names
}

output "ports" {
  description = "Every port by name: config.json ports plus the cluster's own (kubernetes.k3s.ports)."
  value       = local.ports
}

output "bastion_clouds" {
  description = "Clouds that get a bastion: those with VMs, plus the cloud of a managed cluster."
  value       = local.bastion_clouds
}

output "gcp_internal_load_balancers" {
  description = "GCP internal load balancers: clouds.gcp.internal_load_balancers plus the K3s API one."
  value       = local.gcp_internal_load_balancers
}

output "k3s_node_identity_config" {
  description = "Service account and join-token secret of the K3s nodes, or null without K3s."
  value       = local.k3s_node_identity_config
}

output "managed_cluster" {
  description = "The managed cluster (kubernetes.engine = managed) with its words translated, or null."
  value       = local.managed_cluster
}

output "kubernetes" {
  description = "Engine, cloud and namespace of the cluster, for Ansible."
  value = local.kubernetes == null ? null : {
    engine    = local.engine
    cloud     = local.kubernetes_cloud
    namespace = local.kubernetes.namespace
  }
}
