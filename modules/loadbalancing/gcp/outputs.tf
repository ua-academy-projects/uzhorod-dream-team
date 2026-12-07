output "api_address" {
  value = google_compute_address.api.address
}

output "ingress_address" {
  value = google_compute_address.ingress.address
}
