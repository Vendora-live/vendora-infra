# Edge settings for the zone. Needs a token with Zone Settings:Edit and Zone:Read
# (CLOUDFLARE_API_TOKEN in the environment, never in a file).
data "cloudflare_zone" "this" {
  filter = {
    name = var.zone_name
  }
}

locals {
  zone_id = data.cloudflare_zone.this.zone_id

  # setting_id => value. "strict" validates the origin certificate, so a
  # client-to-Cloudflare-to-origin path is never plain HTTP or unverified.
  settings = {
    ssl              = "strict"
    always_use_https = "on"
    min_tls_version  = "1.2"
    tls_1_3          = "on"
    # Global Authenticated Origin Pulls: Cloudflare presents its shared client
    # certificate to the origin, nginx (ssl_verify_client on) rejects anyone else.
    tls_client_auth = "on"
  }
}

resource "cloudflare_zone_setting" "this" {
  for_each = local.settings

  zone_id    = local.zone_id
  setting_id = each.key
  value      = each.value
}

# Zone-level Authenticated Origin Pulls only works with a certificate we upload
# ourselves; we use the global mode (tls_client_auth above), so this stays off.
resource "cloudflare_authenticated_origin_pulls_settings" "this" {
  zone_id = local.zone_id
  enabled = false
}
