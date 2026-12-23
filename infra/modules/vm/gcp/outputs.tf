output "vm" {
  value = {
    name        = google_compute_instance.vm.name
    internal_ip = var.spec.ip
    self_link   = google_compute_instance.vm.self_link
  }
}

output "labels" {
  value = google_compute_instance.vm.labels
}

output "tags" {
  value = google_compute_instance.vm.tags
}
