output "network" {
  value = {
    id                  = google_compute_network.main.id
    name                = google_compute_network.main.name
    subnet_ids          = { for k, s in google_compute_subnetwork.subnet : k => s.id }
    subnet_networks     = { for k, s in google_compute_subnetwork.subnet : k => s.network }
    pods_range_name     = var.pod_cidr != null ? local.pods_range_name : null
    services_range_name = var.service_cidr != null ? local.services_range_name : null
  }
}
