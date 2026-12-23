locals {
  c = google_container_cluster.gke
  p = google_container_node_pool.nodes
}

output "cluster" {
  value = {
    cloud       = "gcp"
    name        = local.c.name
    location    = var.zone
    endpoint    = local.c.private_cluster_config[0].private_endpoint
    oidc_issuer = "https://container.googleapis.com/v1/projects/${var.project_id}/locations/${var.zone}/clusters/${var.name}"
  }
}

output "cluster_name" {
  value = local.c.name
}

output "remove_default_node_pool" {
  value = local.c.remove_default_node_pool
}

output "deletion_protection" {
  value = local.c.deletion_protection
}

output "private_endpoint_only" {
  value = local.c.private_cluster_config[0].enable_private_endpoint
}

output "private_nodes" {
  value = local.c.private_cluster_config[0].enable_private_nodes
}

output "datapath_provider" {
  value = local.c.datapath_provider
}

output "workload_pool" {
  value = local.c.workload_identity_config[0].workload_pool
}

output "release_channel" {
  value = local.c.release_channel[0].channel
}

output "authorized_networks" {
  value = [for b in local.c.master_authorized_networks_config[0].cidr_blocks : b.cidr_block]
}

output "node_count" {
  value = local.p.node_count
}

output "workload_metadata_mode" {
  value = local.p.node_config[0].workload_metadata_config[0].mode
}

output "image_type" {
  value = local.p.node_config[0].image_type
}

output "logging_components" {
  value = local.c.logging_config[0].enable_components
}

output "monitoring_components" {
  value = local.c.monitoring_config[0].enable_components
}
