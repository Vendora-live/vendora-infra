mock_provider "cloudflare" {
  mock_data "cloudflare_zone" {
    defaults = {
      zone_id = "023e105f4ecef8ad9ca31a8372d0c353"
    }
  }
}

run "zone_settings" {
  command = apply

  assert {
    condition     = cloudflare_zone_setting.this["ssl"].value == "strict"
    error_message = "SSL mode must be strict (origin certificate is validated)."
  }
  assert {
    condition     = cloudflare_zone_setting.this["always_use_https"].value == "on"
    error_message = "Always Use HTTPS must be on."
  }
  assert {
    condition     = cloudflare_zone_setting.this["min_tls_version"].value == "1.2"
    error_message = "Minimum TLS version must be 1.2."
  }
  assert {
    condition     = cloudflare_zone_setting.this["tls_1_3"].value == "on"
    error_message = "TLS 1.3 must be on."
  }
  assert {
    condition     = length(cloudflare_zone_setting.this) == 5
    error_message = "Exactly the five edge settings are managed."
  }
}

run "settings_target_the_looked_up_zone" {
  command = apply

  assert {
    condition     = alltrue([for s in cloudflare_zone_setting.this : s.zone_id == "023e105f4ecef8ad9ca31a8372d0c353"]) && cloudflare_authenticated_origin_pulls_settings.this.zone_id == "023e105f4ecef8ad9ca31a8372d0c353"
    error_message = "All settings must apply to the zone found by name."
  }
}

run "authenticated_origin_pulls_enabled" {
  command = apply

  assert {
    condition     = cloudflare_zone_setting.this["tls_client_auth"].value == "on" && cloudflare_authenticated_origin_pulls_settings.this.enabled == false
    error_message = "Global Authenticated Origin Pulls must be on, the zone-level (own certificate) mode off."
  }
}

run "zone_lookup_by_name" {
  command = apply

  assert {
    condition     = data.cloudflare_zone.this.filter.name == "vendora.live"
    error_message = "Zone must be looked up as vendora.live."
  }
}
