data "cloudflare_zone" "this" {
  filter = {
    name = var.domain
  }
}

# Proxied: browsers talk to Cloudflare, only Cloudflare reaches the api EIP.
resource "cloudflare_dns_record" "api" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = "api.${var.domain}"
  type    = "A"
  content = module.api.public_ip
  proxied = true
  ttl     = 1
}
