output "rules" {
  value = {
    for k, r in google_compute_firewall.rule : k => {
      name          = r.name
      source_ranges = r.source_ranges
      source_tags   = r.source_tags
      target_tags   = r.target_tags
      allow         = { for a in r.allow : a.protocol => a.ports }
    }
  }
}
