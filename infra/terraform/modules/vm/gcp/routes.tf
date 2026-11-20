resource "google_compute_route" "remote" {
  for_each = local.remote_cidrs

  project           = var.cfg.gcp.project_id
  name              = "${var.cfg.network.name}-via-bastion-${each.key}"
  network           = var.network.network_id
  dest_range        = each.value
  next_hop_instance = google_compute_instance.bastion.self_link
  priority          = 900
}
