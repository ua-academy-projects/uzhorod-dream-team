output "name" {
  value = google_compute_instance.this.name
}

output "internal_ip" {
  value = var.ip
}

output "external_ip" {
  value = one(google_compute_address.external[*].address)
}

output "instance_labels" {
  value = google_compute_instance.this.labels
}

output "instance_tags" {
  value = google_compute_instance.this.tags
}

output "self_link" {
  value = google_compute_instance.this.self_link
}
