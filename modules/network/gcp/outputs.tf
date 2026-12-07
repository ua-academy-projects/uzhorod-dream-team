output "network" {
  value = {
    id              = google_compute_network.this.id
    name            = google_compute_network.this.name
    subnet_ids      = { for k, s in google_compute_subnetwork.this : k => s.id }
    subnet_networks = { for k, s in google_compute_subnetwork.this : k => s.network }
  }
}
