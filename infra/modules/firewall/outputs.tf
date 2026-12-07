output "k3s_rules" {
  value = {
    for k, r in {
      nodes            = google_compute_firewall.k3s_nodes
      api              = google_compute_firewall.k3s_api
      etcd             = google_compute_firewall.k3s_etcd
      api_from_bastion = google_compute_firewall.k3s_api_from_bastion
      api_health_check = google_compute_firewall.k3s_api_health_check
      } : k => {
      name          = r.name
      source_tags   = r.source_tags
      source_ranges = r.source_ranges
      target_tags   = r.target_tags
      allow         = { for a in r.allow : a.protocol => a.ports }
    }
  }
}
