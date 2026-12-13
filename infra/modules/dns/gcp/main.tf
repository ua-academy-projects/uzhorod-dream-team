data "google_dns_managed_zone" "selected" {
  name = var.config.managed_zone
}

resource "google_dns_record_set" "role" {
  for_each     = var.config.records
  managed_zone = var.config.managed_zone
  name         = each.value.name
  type         = "A"
  ttl          = each.value.ttl
  rrdatas      = [try(each.value.source == "private_ip" ? var.private_ips[each.value.role] : var.public_ips[each.value.role], "")]

  lifecycle {
    precondition {
      condition     = can(regex("\\.$", each.value.name))
      error_message = "DNS record names must be fully qualified and end with a dot."
    }
    precondition {
      condition     = contains(keys(each.value.source == "private_ip" ? var.private_ips : var.public_ips), each.value.role)
      error_message = "Every DNS record role must have a matching VM address output for its selected source."
    }
    precondition {
      condition     = each.value.source != "private_ip" || data.google_dns_managed_zone.selected.visibility == "private"
      error_message = "Private VM addresses can only be published in a private Cloud DNS zone."
    }
  }
}

output "record_names" {
  value = { for key, record in google_dns_record_set.role : key => record.name }
}
