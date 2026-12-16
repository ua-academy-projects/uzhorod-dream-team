resource "google_container_cluster" "k8s" {
  name       = var.config.prefix
  location   = var.zone
  network    = var.network_id
  subnetwork = var.subnet_id

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false

  ip_allocation_policy {
    cluster_ipv4_cidr_block  = var.network.pods_cidr
    services_ipv4_cidr_block = var.network.services_cidr
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = true
  }

  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = var.network.subnet_cidr
      display_name = "vms-and-tailscale"
    }
  }
}
