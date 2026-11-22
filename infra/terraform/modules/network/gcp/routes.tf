resource "google_compute_route" "remote" {
  for_each = var.remote_cidrs

  project     = var.cfg.gcp.project_id
  name        = "${var.cfg.name_prefix}-via-bastion-${each.key}"
  network     = google_compute_network.main.id
  dest_range  = each.value
  next_hop_ip = google_compute_address.bastion_private.address
  priority    = 900
}
