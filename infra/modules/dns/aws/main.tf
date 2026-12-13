data "aws_route53_zone" "selected" {
  zone_id = var.config.hosted_zone_id
}

resource "aws_route53_record" "role" {
  for_each = var.config.records
  zone_id  = var.config.hosted_zone_id
  name     = each.value.name
  type     = "A"
  ttl      = each.value.ttl
  records  = [try(each.value.source == "private_ip" ? var.private_ips[each.value.role] : var.public_ips[each.value.role], "")]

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
      condition     = each.value.source != "private_ip" || data.aws_route53_zone.selected.private_zone
      error_message = "Private VM addresses can only be published in a private Route 53 hosted zone."
    }
  }
}

output "record_names" {
  value = { for key, record in aws_route53_record.role : key => record.fqdn }
}
