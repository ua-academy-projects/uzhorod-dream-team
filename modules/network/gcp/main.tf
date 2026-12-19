locals {
  pods_range_name     = "${var.name}-pods"
  services_range_name = "${var.name}-services"

  # the pods and the services of a managed cluster (VPC-native GKE), its nodes are in the private subnet; none for k3s
  secondary_ranges = [
    for r in [
      { name = local.pods_range_name, cidr = var.pod_cidr },
      { name = local.services_range_name, cidr = var.service_cidr },
    ] : r if r.cidr != null
  ]
}

resource "google_compute_network" "main" {
  name                    = "${var.name}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "subnet" {
  for_each = var.subnets

  name                     = each.value.name
  region                   = var.region
  network                  = google_compute_network.main.id
  ip_cidr_range            = each.value.cidr
  private_ip_google_access = true

  # without it a range removed from the config (managed -> k3s) stays in the subnet and gives no diff
  send_secondary_ip_range_if_empty = each.key == "private" ? true : null

  dynamic "secondary_ip_range" {
    for_each = each.key == "private" ? local.secondary_ranges : []

    content {
      range_name    = secondary_ip_range.value.name
      ip_cidr_range = secondary_ip_range.value.cidr
    }
  }
}
