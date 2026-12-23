moved {
  from = google_compute_network.this
  to   = google_compute_network.vpc
}

moved {
  from = google_compute_subnetwork.this
  to   = google_compute_subnetwork.nodes
}

moved {
  from = google_compute_router.this
  to   = google_compute_router.nat
}

moved {
  from = google_compute_router_nat.this
  to   = google_compute_router_nat.nat
}
