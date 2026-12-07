data "cloudflare_zone" "this" {
  filter = {
    name = var.zone
  }
}

# DNS only (not proxied): the client reaches the load balancer directly and Traefik serves the certificate of cert-manager.
# (cert-manager does not need it: DNS-01 works either way.) An IP address (GCP) gets an A record, a DNS name (AWS NLB) a CNAME.
locals {
  type = can(regex("^[0-9.]+$", var.address)) ? "A" : "CNAME"
}

resource "cloudflare_dns_record" "a" {
  for_each = toset(var.domains)

  zone_id = data.cloudflare_zone.this.zone_id
  name    = each.key
  type    = local.type
  content = var.address
  ttl     = 300
  proxied = false
}
