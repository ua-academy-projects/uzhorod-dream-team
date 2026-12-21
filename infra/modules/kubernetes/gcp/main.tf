data "google_client_config" "current" {}

locals {
  roles = merge([
    for name, node in var.nodes : {
      for role in concat(node.roles, ["roles/container.defaultNodeServiceAccount"]) : "${name}/${role}" => { node = name, role = role }
    }
  ]...)
  reads = merge([
    for name, node in var.nodes : { for secret in node.secrets : "${name}/${secret}" => { node = name, secret = secret } }
  ]...)
}

resource "google_container_cluster" "k8s" {
  name       = var.config.prefix
  location   = var.zone
  network    = var.network_id
  subnetwork = var.subnet_id

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false

  release_channel {
    channel = "REGULAR"
  }

  ip_allocation_policy {
    cluster_ipv4_cidr_block  = var.network.pods_cidr
    services_ipv4_cidr_block = var.network.services_cidr
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = true
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]

    managed_prometheus {
      enabled = false
    }
  }

  master_authorized_networks_config {
    cidr_blocks {
      cidr_block   = var.network.subnet_cidr
      display_name = "vms-and-tailscale"
    }
  }
}

resource "google_service_account" "node" {
  for_each     = var.nodes
  account_id   = "${var.config.prefix}-${each.key}"
  display_name = "GKE node pool ${var.config.prefix}-${each.key}"
}

resource "google_project_iam_member" "node" {
  for_each = local.roles
  project  = data.google_client_config.current.project
  role     = each.value.role
  member   = google_service_account.node[each.value.node].member
}

resource "google_secret_manager_secret_iam_member" "node" {
  for_each  = local.reads
  secret_id = var.secret_ids[each.value.secret]
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.node[each.value.node].member
}

resource "google_container_node_pool" "node" {
  for_each   = var.nodes
  name       = "${var.config.prefix}-${each.key}"
  cluster    = google_container_cluster.k8s.name
  location   = var.zone
  node_count = 1

  node_config {
    machine_type    = each.value.size
    disk_type       = each.value.disk_type
    disk_size_gb    = each.value.disk_gb
    service_account = google_service_account.node[each.key].email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    tags            = var.firewall
    labels          = { vm = each.key }
  }

  depends_on = [google_project_iam_member.node, google_secret_manager_secret_iam_member.node]
}
