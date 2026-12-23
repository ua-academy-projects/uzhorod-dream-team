moved {
  from = google_compute_instance.this
  to   = google_compute_instance.bastion
}

moved {
  from = google_compute_route.this
  to   = google_compute_route.to_peer
}
