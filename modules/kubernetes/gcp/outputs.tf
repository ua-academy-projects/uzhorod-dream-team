output "cluster" {
  value = {
    id                   = google_container_cluster.main.id
    name                 = google_container_cluster.main.name
    location             = google_container_cluster.main.location
    api_address          = google_container_cluster.main.private_cluster_config[0].private_endpoint
    issuer               = "https://container.googleapis.com/v1/${google_container_cluster.main.id}"
    ingress_address      = google_compute_address.ingress.address
    ingress_address_name = google_compute_address.ingress.name # the annotation of the Service takes the name
  }
}
