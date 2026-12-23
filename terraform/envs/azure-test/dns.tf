# DNS only (proxied = false): Azure does not issue its free certificates behind
# the Cloudflare proxy, and Cloudflare's free one does not cover api.test.*.
data "cloudflare_zone" "this" {
  filter = {
    name = var.domain
  }
}

resource "cloudflare_dns_record" "api" {
  count = var.deploy_apps ? 1 : 0

  zone_id = data.cloudflare_zone.this.zone_id
  name    = local.api_host
  type    = "CNAME"
  content = "${azurerm_container_app.backend[0].name}.${azurerm_container_app_environment.main.default_domain}"
  proxied = false
  ttl     = 300
}

# Proves to Azure that the name is ours.
resource "cloudflare_dns_record" "api_verify" {
  count = var.deploy_apps ? 1 : 0

  zone_id = data.cloudflare_zone.this.zone_id
  name    = "asuid.${local.api_host}"
  type    = "TXT"
  content = "\"${azurerm_container_app.backend[0].custom_domain_verification_id}\""
  proxied = false
  ttl     = 300
}

resource "azurerm_container_app_custom_domain" "api" {
  count = var.deploy_apps ? 1 : 0

  name             = local.api_host
  container_app_id = azurerm_container_app.backend[0].id

  lifecycle {
    # The managed certificate is bound outside Terraform.
    ignore_changes = [certificate_binding_type, container_app_environment_certificate_id]
  }

  depends_on = [time_sleep.api_dns]
}

resource "time_sleep" "api_dns" {
  count = var.deploy_apps ? 1 : 0

  create_duration = "90s"
  triggers = {
    target = cloudflare_dns_record.api[0].content
    verify = cloudflare_dns_record.api_verify[0].content
  }
}

resource "azurerm_container_app_environment_managed_certificate" "api" {
  count = var.deploy_apps ? 1 : 0

  name                         = "api-test"
  container_app_environment_id = azurerm_container_app_environment.main.id
  subject_name                 = local.api_host
  domain_control_validation    = "CNAME"
  tags                         = merge(local.tags, { Component = "api" })

  depends_on = [azurerm_container_app_custom_domain.api]
}

resource "cloudflare_dns_record" "web" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = local.web_host
  type    = "CNAME"
  content = azurerm_static_web_app.web.default_host_name
  proxied = false
  ttl     = 300
}
