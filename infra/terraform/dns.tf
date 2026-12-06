resource "cloudflare_dns_record" "ui" {
  zone_id = var.cloudflare_zone
  name    = local.cfg.cloudflare.domain
  type    = "A"
  content = module.load_balancer.ips[local.cfg.cloudflare.load_balancer]
  proxied = true
  ttl     = 1
}

resource "cloudflare_dns_record" "www" {
  zone_id = var.cloudflare_zone
  name    = "www.${local.cfg.cloudflare.domain}"
  type    = "CNAME"
  content = cloudflare_dns_record.ui.name
  proxied = true
  ttl     = 1
}
